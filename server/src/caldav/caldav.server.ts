import { Inject, Injectable } from "@nestjs/common";
import type { NextFunction, Request, Response } from "express";
import Koa, { Context } from "koa";
import caldavAdapter, { CalDavAdapterCalendar, CalDavAdapterEvent, CalDavAdapterUser, CalendarEventQuery } from "caldav-adapter";
import { UserService } from "../user.service";
import { DELETION_RETENTION_MONTHS } from "../sync.service";
import { CalDavCalendar, CalDavResource, CalDavService } from "./caldav.service";
import { CalDavError } from "./caldav-error";
import { wrapCalendar } from "./timeblock-ical";
import { toDay, toHexColor } from "./timeblock";

export const CALDAV_PATH = "/caldav";
const CALENDAR_ROOT = "calendars";
const SYNC_TOKEN_PREFIX = "urn:timesquirrel:sync:";

interface CalDavUser extends CalDavAdapterUser {
	userId: number;
}

interface Calendar extends CalDavAdapterCalendar {
	project: CalDavCalendar;
}

interface CalendarEvent extends CalDavAdapterEvent {
	syncDate: number;
	// The VEVENTs of the resource (if requested)
	events?: string;
}

interface CalDavState {
	// Time when the request started. Used as sync token, CTag and ETag of all calendars
	requestTime: number;
	calendars?: Map<string, Calendar>;
}

/**
 * Thrown for sync tokens that are unknown or too old (RFC 6578 section 3.2). The client has to sync the whole calendar again
 */
class InvalidSyncTokenError extends Error {}

function readOnly(): never {
	throw new CalDavError(403, "Calendars are read only");
}

function toResourceId(eventId: string): string {
	return eventId.replace(/\.ics$/, "");
}

/**
 * Read-only CalDAV server for the timeblocks of a user, using caldav-adapter (a Koa middleware).
 * Every project is a calendar, every timeblock (with its overrides of the same project) is a calendar object resource.
 *
 * URL layout:
 * - `/caldav/` (root, used for discovery, `/.well-known/caldav` redirects there)
 * - `/caldav/principals/{userId}/`
 * - `/caldav/calendars/{userId}/` (calendar home)
 * - `/caldav/calendars/{userId}/{projectIdHash}/` (calendar of a project)
 * - `/caldav/calendars/{userId}/{projectIdHash}/{syncIdHash}.ics` (calendar object resource of a timeblock)
 *
 * Calendar apps authenticate with HTTP Basic auth (the userId as user name and the token of a CalDAV session as password).
 *
 * Sync tokens are the time a request started. Changes are found by comparing it to the syncDate of SyncEntry and Deletion.
 * This works because {@link SyncService} writes in a transaction and takes its syncDate inside of it.
 *
 * Register {@link middleware} before the CORS middleware, which would answer all OPTIONS requests itself (see `configureApp()`).
 */
@Injectable()
export class CalDavServer {
	@Inject(CalDavService)
	private readonly calDavService: CalDavService;

	@Inject(UserService)
	private readonly userService: UserService;

	readonly middleware: (req: Request, res: Response, next: NextFunction) => void;

	constructor(calDavService: CalDavService, userService: UserService) {
		this.calDavService = calDavService;
		this.userService = userService;

		const koa = new Koa();
		koa.use(async (ctx, next) => {
			// Taken before anything is loaded, so changes that happen during the request are included in the next sync
			(ctx.state as CalDavState).requestTime = Date.now();
			try {
				await next();
			}
			catch(error) {
				if(!(error instanceof InvalidSyncTokenError)) {
					throw error;
				}
				ctx.status = 403;
				ctx.type = "application/xml; charset=utf-8";
				ctx.body = '<?xml version="1.0" encoding="utf-8"?>\n<D:error xmlns:D="DAV:"><D:valid-sync-token/></D:error>';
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
				getEventsByDate: async (ctx, { user, calendarId, start, end, fullData, componentType }) => {
					const calendar = (await this.getCalendars(ctx, user)).get(calendarId);
					if(!calendar || !this.isEventComponent(componentType)) {
						return [];
					}
					const resources = await this.calDavService.getResources(user.userId, calendar.project, {
						fullData: !!fullData,
						range: { start: start && toDay(start), end: end && toDay(end) },
					});
					return resources.map(resource => this.toEvent(user, calendarId, resource));
				},
				getEvent: async (ctx, { user, calendarId, eventId }) => {
					const calendar = (await this.getCalendars(ctx, user)).get(calendarId);
					if(!calendar) {
						return null;
					}
					const [resource] = await this.calDavService.getResources(user.userId, calendar.project, {
						resourceIds: [toResourceId(eventId)],
						fullData: true,
					});
					return resource ? this.toEvent(user, calendarId, resource) : null;
				},
				getETag: (ctx, item) => `"${"eventId" in item ? item.syncDate : (ctx.state as CalDavState).requestTime}"`,
				buildICS: async (_ctx, events) => Array.isArray(events)
					? wrapCalendar(events.map(event => event.events ?? "").join(""))
					: events.ical ?? "",
				createEvent: readOnly,
				updateEvent: readOnly,
				deleteEvent: readOnly,
				createCalendar: readOnly,
				updateCalendar: readOnly,
				deleteCalendar: readOnly,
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
		// The userId is the user name
		const userId = Number(credentials.username);
		if(!Number.isInteger(userId) || (credentials.principalId && credentials.principalId !== String(userId))) {
			return null;
		}
		if(!(await this.userService.checkCalDavSession(userId, credentials.password))) {
			return null;
		}
		const principalId = String(userId);
		return { principalId, principalName: principalId, userId };
	}

	/**
	 * Returns the calendars of [user] (one per project), keyed by calendarId
	 */
	private async getCalendars(ctx: Context, user: CalDavUser): Promise<Map<string, Calendar>> {
		const state = ctx.state as CalDavState;
		// Calendars are requested multiple times per request
		if(state.calendars) {
			return state.calendars;
		}
		const syncToken = SYNC_TOKEN_PREFIX + state.requestTime;
		state.calendars = new Map();
		for(const project of await this.calDavService.getCalendars(user.userId)) {
			state.calendars.set(project.projectIdHash, {
				calendarId: project.projectIdHash,
				name: project.name,
				description: "",
				color: toHexColor(project.color),
				// Events use floating times, which are displayed in the local time of the calendar app
				timezone: "",
				readonly: true,
				has_vtodo: false,
				// Also used as CTag
				synctoken: syncToken,
				project,
			});
		}
		return state.calendars;
	}

	private async getEventsForCalendar(
		ctx: Context,
		user: CalDavUser,
		calendarId: string,
		{ fullData, componentType, syncToken }: CalendarEventQuery,
	): Promise<CalendarEvent[]> {
		const calendar = (await this.getCalendars(ctx, user)).get(calendarId);
		if(!calendar || !this.isEventComponent(componentType)) {
			return [];
		}
		if(!syncToken) {
			const resources = await this.calDavService.getResources(user.userId, calendar.project, { fullData: !!fullData });
			return resources.map(resource => this.toEvent(user, calendarId, resource));
		}

		const since = this.parseSyncToken(syncToken);
		const { changed, deleted } = await this.calDavService.getChanges(user.userId, calendar.project, since, !!fullData);
		const deletedAt = new Date((ctx.state as CalDavState).requestTime);
		return [
			...changed.map(resource => this.toEvent(user, calendarId, resource)),
			...deleted.map(resourceId => ({ ...this.toEvent(user, calendarId, { resourceId, syncDate: 0 }), deleted_at: deletedAt })),
		];
	}

	/**
	 * Returns the time of [syncToken].
	 * Throws {@link InvalidSyncTokenError} if it is unknown or older than the retention of deletions (so they might be missing).
	 */
	private parseSyncToken(syncToken: string): number {
		const since = syncToken.startsWith(SYNC_TOKEN_PREFIX) ? Number(syncToken.substring(SYNC_TOKEN_PREFIX.length)) : NaN;
		const oldestValid = new Date();
		oldestValid.setMonth(oldestValid.getMonth() - DELETION_RETENTION_MONTHS);
		if(!Number.isInteger(since) || since < oldestValid.getTime() || since > Date.now()) {
			throw new InvalidSyncTokenError();
		}
		return since;
	}

	private isEventComponent(componentType?: string): boolean {
		return !componentType || componentType.toUpperCase() === "VEVENT";
	}

	private toEvent(user: CalDavUser, calendarId: string, resource: CalDavResource): CalendarEvent {
		return {
			eventId: resource.resourceId,
			href: `${CALDAV_PATH}/${CALENDAR_ROOT}/${user.principalId}/${encodeURIComponent(calendarId)}/${encodeURIComponent(resource.resourceId)}.ics`,
			// caldav-adapter reads properties for filters from it
			ical: resource.events !== undefined ? wrapCalendar(resource.events) : undefined,
			events: resource.events,
			deleted_at: null,
			syncDate: resource.syncDate,
		};
	}
}
