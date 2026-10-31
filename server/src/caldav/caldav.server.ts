import { Inject, Injectable } from "@nestjs/common";
import type { NextFunction, Request, Response } from "express";
import Koa, { Context } from "koa";
import caldavAdapter, { CalDavAdapterCalendar, CalDavAdapterEvent, CalDavAdapterUser } from "caldav-adapter";
import { CalDavLogin, UserService } from "../user.service";
import { CalDavEntryInfo, CalDavService } from "./caldav.service";
import { createTimezoneCalendar, mergeCalendars } from "./timeblock-ical";

export const CALDAV_PATH = "/caldav";
const CALENDAR_ROOT = "calendars";
const CALENDAR_ID = "timeblocks";
const SYNC_TOKEN_PREFIX = "urn:timesquirrel:sync:";

interface User extends CalDavAdapterUser {
	login: CalDavLogin;
}

interface Calendar extends CalDavAdapterCalendar {
	syncDate: number;
}

interface CalendarEvent extends CalDavAdapterEvent {
	syncDate: number;
}

function forbidden(): never {
	throw Object.assign(new Error("The calendar is read-only"), { status: 403, expose: true });
}

/**
 * Read-only CalDAV server for the timeblocks of a user, using caldav-adapter (a Koa middleware).
 *
 * URL layout:
 * - `/caldav/` (root, used for discovery)
 * - `/caldav/principals/{userId}/`
 * - `/caldav/calendars/{userId}/` (calendar home)
 * - `/caldav/calendars/{userId}/timeblocks/` (calendar)
 * - `/caldav/calendars/{userId}/timeblocks/{syncIdHash}.ics` (calendar object resource, see {@link CalDavService})
 *
 * Calendar apps authenticate with HTTP Basic auth (user name and the token of a CalDAV session).
 * Register {@link middleware} before the CORS middleware, which would answer all OPTIONS requests itself.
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
		koa.use(caldavAdapter<User, Calendar, CalendarEvent>({
			caldavRoot: CALDAV_PATH,
			calendarRoot: CALENDAR_ROOT,
			principalRoot: "principals",
			authRealm: "TimeSquirrel",
			authenticate: (_ctx, credentials) => this.authenticate(credentials),
			data: {
				getCalendarId: (_ctx, calendar) => calendar.calendarId,
				getCalendar: async (ctx, { calendarId, user }) => calendarId === CALENDAR_ID ? this.getCalendar(ctx, user) : null,
				getCalendarsForPrincipal: async (ctx, { user }) => [await this.getCalendar(ctx, user)],
				getEventsForCalendar: (ctx, query) => this.getEventsForCalendar(ctx, query.user, query),
				getEventsByDate: async (_ctx, { user, start, end, fullData, componentType }) => {
					if(!this.isEventComponent(componentType)) {
						return [];
					}
					const entries = await this.calDavService.getEntries(user.login.userId, !!fullData, {
						start: start?.getTime(),
						end: end?.getTime(),
					});
					return entries.map(entry => this.toEvent(user, entry));
				},
				getEvent: async (_ctx, { user, eventId }) => {
					const syncIdHash = eventId.replace(/\.ics$/, "");
					const [entry] = await this.calDavService.getEntriesBySyncIdHash(user.login.userId, [syncIdHash], true);
					return entry && !entry.deleted ? this.toEvent(user, entry) : null;
				},
				getETag: (_ctx, item) => `"${item.syncDate}"`,
				buildICS: async (_ctx, events) => Array.isArray(events)
					? mergeCalendars(events.map(event => event.ical ?? ""))
					: events.ical ?? "",
				createEvent: async () => forbidden(),
				updateEvent: async () => forbidden(),
				deleteEvent: async () => forbidden(),
				createCalendar: async () => forbidden(),
				updateCalendar: async () => forbidden(),
				deleteCalendar: async () => forbidden(),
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

	private async authenticate(credentials: { username: string; password: string; principalId?: string }): Promise<User | null> {
		const login = await this.userService.checkCalDavLogin(credentials.username, credentials.password);
		if(!login || (credentials.principalId && credentials.principalId !== String(login.userId))) {
			return null;
		}
		return {
			principalId: String(login.userId),
			principalName: credentials.username,
			login,
		};
	}

	private async getCalendar(ctx: Context, user: User): Promise<Calendar> {
		// Calendar data is requested multiple times per request
		if(ctx.state.timeblockCalendar) {
			return ctx.state.timeblockCalendar;
		}
		const userId = user.login.userId;
		await this.calDavService.ensureEntries(userId);
		const syncDate = await this.calDavService.getSyncToken(userId);
		const calendar: Calendar = {
			calendarId: CALENDAR_ID,
			name: "TimeSquirrel",
			description: "Timeblocks",
			timezone: createTimezoneCalendar(await this.calDavService.getTimezone(userId)),
			readonly: true,
			has_vtodo: false,
			synctoken: SYNC_TOKEN_PREFIX + syncDate,
			syncDate,
		};
		ctx.state.timeblockCalendar = calendar;
		return calendar;
	}

	private async getEventsForCalendar(
		ctx: Context,
		user: User,
		{ fullData, componentType, showDeleted, syncToken }: { fullData?: boolean; componentType?: string; showDeleted?: boolean; syncToken?: string | null },
	): Promise<CalendarEvent[]> {
		if(!this.isEventComponent(componentType)) {
			return [];
		}
		const userId = user.login.userId;
		let entries: CalDavEntryInfo[];
		if(syncToken) {
			// caldav-adapter can not tell clients that a sync token is invalid. For unknown or outdated tokens all entries are returned,
			// including all tombstones that still exist (older ones might already be pruned, see CalDavService)
			const previousSyncDate = syncToken.startsWith(SYNC_TOKEN_PREFIX) ? Number(syncToken.substring(SYNC_TOKEN_PREFIX.length)) : NaN;
			const isValid = Number.isInteger(previousSyncDate) && previousSyncDate >= user.login.lastSync;
			entries = await this.calDavService.getChangedEntries(userId, isValid ? previousSyncDate : -1, !!fullData);
		}
		else {
			entries = await this.calDavService.getEntries(userId, !!fullData);
		}

		// Only sync-collection reports ask for deleted entries. Remember how far this session has synced, so tombstones can be pruned
		if(showDeleted) {
			const calendar = await this.getCalendar(ctx, user);
			if(calendar.syncDate > user.login.lastSync) {
				await this.userService.updateSessionLastSync(user.login.sessionId, calendar.syncDate);
			}
		}
		return entries.map(entry => this.toEvent(user, entry));
	}

	private isEventComponent(componentType?: string): boolean {
		return !componentType || componentType.toUpperCase() === "VEVENT";
	}

	private toEvent(user: User, entry: CalDavEntryInfo): CalendarEvent {
		return {
			eventId: entry.syncIdHash,
			href: `${CALDAV_PATH}/${CALENDAR_ROOT}/${user.principalId}/${CALENDAR_ID}/${encodeURIComponent(entry.syncIdHash)}.ics`,
			ical: entry.ics,
			deleted_at: entry.deleted ? new Date(entry.syncDate) : null,
			syncDate: entry.syncDate,
		};
	}
}
