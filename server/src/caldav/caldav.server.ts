import { Inject, Injectable } from "@nestjs/common";
import type { NextFunction, Request, Response } from "express";
import Koa, { Context } from "koa";
import caldavAdapter, { CalDavAdapterCalendar, CalDavAdapterCalendarUpdates, CalDavAdapterEvent, CalDavAdapterNewCalendar, CalDavAdapterUser } from "caldav-adapter";
import { CalDavLogin, UserService } from "../user.service";
import { CalDavResourceInfo, CalDavService } from "./caldav.service";
import { CalDavWriteService } from "./caldav-write.service";
import { wrapCalendar } from "./timeblock-ical";
import { CalDavError } from "./caldav-error";
import { toHexColor } from "./project";

export const CALDAV_PATH = "/caldav";
const CALENDAR_ROOT = "calendars";
const SYNC_TOKEN_PREFIX = "urn:timesquirrel:sync:";
const LAST_SYNC_PRECISION = 60 * 1000;

interface CalDavUser extends CalDavAdapterUser {
	login: CalDavLogin;
}

interface Calendar extends CalDavAdapterCalendar {
	syncDate: number;
}

interface CalendarEvent extends CalDavAdapterEvent {
	syncDate: number;
	// The VEVENTs of the resource (if requested)
	events?: string[];
}

function forbidden(): never {
	throw new CalDavError(403, "Calendars can not be replaced");
}

function toSyncIdHash(eventId: string): string {
	return eventId.replace(/\.ics$/, "");
}

/**
 * CalDAV server for the timeblocks of a user, using caldav-adapter (a Koa middleware).
 * Every project is a calendar. Changes are stored by {@link CalDavWriteService}.
 *
 * URL layout:
 * - `/caldav/` (root, used for discovery)
 * - `/caldav/principals/{userId}/`
 * - `/caldav/calendars/{userId}/` (calendar home)
 * - `/caldav/calendars/{userId}/{projectSyncIdHash}/` (calendar of a project, can be created, renamed, recolored and deleted)
 * - `/caldav/calendars/{userId}/{projectSyncIdHash}/{syncIdHash}.ics` (calendar object resource, see {@link CalDavService})
 *
 * Calendar apps authenticate with HTTP Basic auth (user name and the token of a CalDAV session).
 * Register {@link middleware} before the CORS middleware, which would answer all OPTIONS requests itself.
 */
@Injectable()
export class CalDavServer {
	@Inject(CalDavService)
	private readonly calDavService: CalDavService;

	@Inject(CalDavWriteService)
	private readonly calDavWriteService: CalDavWriteService;

	@Inject(UserService)
	private readonly userService: UserService;

	readonly middleware: (req: Request, res: Response, next: NextFunction) => void;

	constructor(calDavService: CalDavService, calDavWriteService: CalDavWriteService, userService: UserService) {
		this.calDavService = calDavService;
		this.calDavWriteService = calDavWriteService;
		this.userService = userService;

		const koa = new Koa();
		koa.use(async (ctx, next) => {
			await next();
			// The stored data differs from what the client sent (e.g. the summary is normalized), so clients have to fetch it again.
			// Without an ETag they do (RFC 4791 section 5.3.4)
			if(ctx.method === "PUT") {
				ctx.remove("ETag");
			}
		});
		koa.use(caldavAdapter<CalDavUser, Calendar, CalendarEvent>({
			caldavRoot: CALDAV_PATH,
			calendarRoot: CALENDAR_ROOT,
			principalRoot: "principals",
			authRealm: "TimeSquirrel",
			authenticate: (_ctx, credentials) => this.authenticate(credentials),
			data: {
				getCalendarId: (_ctx, calendar) => calendar.calendarId,
				getCalendar: async (ctx, { calendarId, user }) => (await this.getCalendars(ctx, user)).get(calendarId) ?? null,
				getCalendarsForPrincipal: async (ctx, { user }) => [...(await this.getCalendars(ctx, user)).values()],
				getEventsForCalendar: (ctx, query) => this.getEventsForCalendar(ctx, query.user, query.calendarId, query),
				getEventsByDate: async (_ctx, { user, calendarId, start, end, fullData, componentType }) => {
					if(!this.isEventComponent(componentType)) {
						return [];
					}
					const resources = await this.calDavService.getResources(user.login.userId, calendarId, !!fullData, {
						start: start?.getTime(),
						end: end?.getTime(),
					});
					return resources.map(resource => this.toEvent(user, calendarId, resource));
				},
				getEvent: async (_ctx, { user, calendarId, eventId }) => {
					const resource = await this.calDavService.getResource(user.login.userId, calendarId, toSyncIdHash(eventId), true);
					return resource && !resource.deleted ? this.toEvent(user, calendarId, resource) : null;
				},
				getETag: (_ctx, item) => `"${item.syncDate}"`,
				buildICS: async (_ctx, events) => Array.isArray(events)
					? wrapCalendar(events.flatMap(event => event.events ?? []))
					: events.ical ?? "",
				createEvent: (ctx, { user, calendarId, eventId }) => this.putEvent(ctx, user, calendarId, eventId),
				updateEvent: (ctx, { user, calendarId, eventId }) => this.putEvent(ctx, user, calendarId, eventId),
				deleteEvent: async (ctx, { user, calendarId, eventId }) => {
					await this.calDavWriteService.deleteResource(user.login.userId, calendarId, toSyncIdHash(eventId), ctx.get("if-match"));
				},
				createCalendar: (ctx, calendar) => this.createCalendar(ctx, ctx.state.user as CalDavUser, calendar),
				updateCalendar: (ctx, { user, calendarId, updates }) => this.updateCalendar(ctx, user, calendarId, updates),
				deleteCalendar: async (ctx, { user, calendarId }) => {
					await this.calDavWriteService.deleteCalendar(user.login.userId, calendarId);
					delete ctx.state.timeblockCalendars;
				},
			},
		}));
		const handleRequest = koa.callback();

		this.middleware = (req, res, next) => {
			if(req.path === "/.well-known/caldav" || req.path === CALDAV_PATH || req.path.startsWith(`${CALDAV_PATH}/`)) {
				void handleRequest(req, res);
			}
			else {
				next();
			}
		};
	}

	private async authenticate(credentials: { username: string; password: string; principalId?: string }): Promise<CalDavUser | null> {
		const login = await this.userService.checkCalDavLogin(parseInt(credentials.principalId ?? credentials.username) ?? 0, credentials.password);
		if(!login || (credentials.principalId && credentials.principalId !== String(login.userId))) {
			return null;
		}
		// The userId is the user name of CalDAV logins
		const principalId = String(login.userId);
		return { principalId, principalName: principalId, login };
	}

	/**
	 * Returns the calendars of [user] (one per project), keyed by calendarId
	 */
	private async getCalendars(ctx: Context, user: CalDavUser): Promise<Map<string, Calendar>> {
		// Calendar data is requested multiple times per request
		if(ctx.state.timeblockCalendars) {
			return ctx.state.timeblockCalendars;
		}
		const userId = user.login.userId;
		const calendars = new Map<string, Calendar>();
		for(const project of await this.calDavService.getCalendars(userId)) {
			calendars.set(project.syncIdHash, {
				calendarId: project.syncIdHash,
				name: project.name,
				description: "",
				color: toHexColor(project.color),
				// Events use floating times, which are displayed in the local time of the calendar app
				timezone: "",
				readonly: false,
				has_vtodo: false,
				synctoken: SYNC_TOKEN_PREFIX + project.syncToken,
				syncDate: project.syncToken,
			});
		}
		ctx.state.timeblockCalendars = calendars;
		return calendars;
	}

	private async getEventsForCalendar(
		ctx: Context,
		user: CalDavUser,
		calendarId: string,
		{ fullData, componentType, showDeleted, syncToken }: { fullData?: boolean; componentType?: string; showDeleted?: boolean; syncToken?: string | null },
	): Promise<CalendarEvent[]> {
		if(!this.isEventComponent(componentType)) {
			return [];
		}
		const { userId, sessionId, lastSync } = user.login;
		let resources: CalDavResourceInfo[];
		if(syncToken) {
			// caldav-adapter can not tell clients that a sync token is invalid. For unknown or outdated tokens all resources are returned,
			// including all tombstones that still exist (older ones are already pruned, see CalDavService)
			const previousSyncDate = syncToken.startsWith(SYNC_TOKEN_PREFIX) ? Number(syncToken.substring(SYNC_TOKEN_PREFIX.length)) : NaN;
			const calendarSyncToken = (await this.getCalendars(ctx, user)).get(calendarId)?.syncDate ?? 0;
			const isValid = Number.isInteger(previousSyncDate) && this.calDavService.isSyncTokenValid(previousSyncDate, calendarSyncToken);
			resources = await this.calDavService.getChangedResources(userId, calendarId, isValid ? previousSyncDate : -1, !!fullData);
		}
		else {
			resources = await this.calDavService.getResources(userId, calendarId, !!fullData);
		}

		// Only sync-collection reports ask for deleted resources. The time of the last sync is shown in the app.
		// Calendar apps sync often and every calendar separately, so it is only updated once per minute
		const now = Date.now();
		if(showDeleted && now - lastSync > LAST_SYNC_PRECISION) {
			await this.userService.updateSessionLastSync(sessionId, now);
		}
		return resources.map(resource => this.toEvent(user, calendarId, resource));
	}

	private async putEvent(ctx: Context, user: CalDavUser, calendarId: string, eventId: string): Promise<CalendarEvent> {
		const syncIdHash = toSyncIdHash(eventId);
		// caldav-adapter stores the raw request body there
		await this.calDavWriteService.putResource(user.login.userId, calendarId, syncIdHash, String((ctx.request as { body?: unknown }).body ?? ""));
		// Only used for the ETag header, which is removed for PUT requests
		return { eventId: syncIdHash, syncDate: 0 };
	}

	private async createCalendar(ctx: Context, user: CalDavUser, calendar: CalDavAdapterNewCalendar): Promise<Calendar> {
		if(!calendar.calendarId) {
			throw new CalDavError(400, "The calendar needs an id");
		}
		await this.calDavWriteService.createCalendar(user.login.userId, calendar.calendarId, calendar.name, calendar.color);
		delete ctx.state.timeblockCalendars;
		return (await this.getCalendars(ctx, user)).get(calendar.calendarId)!;
	}

	/**
	 * Changes name and color of the project of the calendar [calendarId] (PROPPATCH).
	 * Other properties (description, time zone and order) are not stored, calendar apps set them on their own.
	 */
	private async updateCalendar(ctx: Context, user: CalDavUser, calendarId: string, updates?: CalDavAdapterCalendarUpdates): Promise<Calendar> {
		if(!updates) {
			forbidden();
		}
		await this.calDavWriteService.updateCalendar(user.login.userId, calendarId, updates.name, updates.color);
		delete ctx.state.timeblockCalendars;
		return (await this.getCalendars(ctx, user)).get(calendarId)!;
	}

	private isEventComponent(componentType?: string): boolean {
		return !componentType || componentType.toUpperCase() === "VEVENT";
	}

	private toEvent(user: CalDavUser, calendarId: string, resource: CalDavResourceInfo): CalendarEvent {
		return {
			eventId: resource.resourceId,
			href: `${CALDAV_PATH}/${CALENDAR_ROOT}/${user.principalId}/${encodeURIComponent(calendarId)}/${encodeURIComponent(resource.resourceId)}.ics`,
			// caldav-adapter reads properties for filters from it
			ical: resource.events && wrapCalendar(resource.events),
			events: resource.events,
			deleted_at: resource.deleted ? new Date(resource.syncDate) : null,
			syncDate: resource.syncDate,
		};
	}
}
