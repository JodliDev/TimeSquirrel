import { Inject, Injectable } from "@nestjs/common";
import ICAL from "ical.js";
import { Kysely } from "kysely";
import { Context } from "koa";
import { KyselyDatabase } from "../database/definitions";
import { UserService } from "../user.service";
import { SyncService } from "../sync.service";
import { CalDavError, createVCalendar, parseTimeblockIcs, TIMEBLOCK_TABLE, vCalendarToString } from "./timeblock-ics";
import { collectEventChanges, collectEventDeletion } from "./timeblock-changes";
import { createHash } from "node:crypto";

const PROJECT_TABLE = "projects";
/** Sync tokens need to be URIs (RFC 6578). The part after the prefix is the time of the sync */
const SYNC_TOKEN_PREFIX = "http://timesquirrel/ns/sync/";

export interface CalDavUser {
	userId: number;
	principalId: string;
	principalName: string;
}

export interface CalDavCalendar {
	calendarId: string;
	name: string;
	description: string;
	color: string;
	order: number;
	timezone: string;
	readonly: boolean;
	synctoken: string;
}

export interface CalDavEvent {
	eventId: string;
	syncDate: number;
	ics?: string | null;
	deleted_at?: number;
}

interface CalendarQuery {
	calendarId: string;
	user: CalDavUser;
	fullData?: boolean;
	showDeleted?: boolean;
	syncToken?: string | null;
}

interface EventQuery {
	eventId: string;
	calendarId: string;
	user: CalDavUser;
}

/** Same as `calculateSyncIdHash()` of the client (see `client/lib/methods.dart`) */
export function calculateSyncIdHash(entry: object) {
	return createHash("sha256").update(JSON.stringify(entry), "utf8").digest("hex");
}

/** Same as `deriveSyncIdHash()` of the client (see `client/lib/methods.dart`) */
export function deriveSyncIdHash(parentSyncIdHash: string, key: string): string {
	return createHash("sha256").update(`${parentSyncIdHash}|${key}`).digest("hex");
}

/** Converts an ARGB integer (as stored by the client) into `#RRGGBB` */
function argbToHex(argb: unknown): string {
	const value = typeof argb === "number" ? argb : 0;
	return `#${(value & 0xFFFFFF).toString(16).padStart(6, "0").toUpperCase()}`;
}

function parseSyncToken(syncToken?: string | null): number | undefined {
	if(!syncToken?.startsWith(SYNC_TOKEN_PREFIX)) {
		return undefined;
	}
	const time = Number(syncToken.slice(SYNC_TOKEN_PREFIX.length));
	return Number.isFinite(time) ? time : undefined;
}

/** Event ids are the syncIdHash of the timeblock. Clients usually add `.ics` to them */
function toSyncIdHash(eventId: string): string {
	return eventId.endsWith(".ics") ? eventId.slice(0, -4) : eventId;
}

function calendarsReadOnly(ctx: Context): never {
	ctx.throw(403, "Calendars can only be changed in TimeSquirrel");
}

/**
 * Data layer for caldav-adapter. Every project is a calendar and every timeblock with an ics is an event.
 * Events can be created, changed and deleted (and are synced to the clients like changes of other devices).
 * Calendars are read-only.
 */
@Injectable()
export class CalDavService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;

	@Inject(UserService)
	private readonly userService: UserService;

	@Inject(SyncService)
	private readonly syncService: SyncService;

	constructor(db: Kysely<KyselyDatabase>, userService: UserService, syncService: SyncService) {
		this.db = db;
		this.userService = userService;
		this.syncService = syncService;
	}

	/** Username is the userId, password is the token of a CalDav session */
	async authenticate(_ctx: Context, { username, password, principalId }: { username: string; password: string; principalId?: string }): Promise<CalDavUser | null> {
		const userId = Number(username);
		if(!Number.isInteger(userId) || (principalId && principalId !== username)) {
			return null;
		}
		if(!(await this.userService.checkSession(userId, password, true))) {
			return null;
		}
		return { userId, principalId: username, principalName: username };
	}

	private calendarsQuery(user: CalDavUser) {
		return this.db
			.selectFrom("SyncEntry")
			.select(["syncIdHash", "payload"])
			.where("userId", "=", user.userId)
			.where("tableName", "=", PROJECT_TABLE);
	}

	private toCalendar(entry: { syncIdHash: string; payload: string }): CalDavCalendar {
		const project = JSON.parse(entry.payload);
		return {
			calendarId: entry.syncIdHash,
			name: project.name ?? "",
			description: "",
			color: argbToHex(project.color),
			order: 0,
			timezone: "",
			readonly: false,
			synctoken: `${SYNC_TOKEN_PREFIX}${Date.now()}`,
		};
	}

	async getCalendarsForPrincipal(_ctx: Context, { user }: { user: CalDavUser }): Promise<CalDavCalendar[]> {
		const entries = await this.calendarsQuery(user).execute();
		return entries.map(entry => this.toCalendar(entry));
	}

	async getCalendar(_ctx: Context, { calendarId, user }: { calendarId: string; user: CalDavUser }): Promise<CalDavCalendar | undefined> {
		const entry = await this.calendarsQuery(user)
			.where("syncIdHash", "=", calendarId)
			.executeTakeFirst();
		return entry && this.toCalendar(entry);
	}

	getCalendarId(_ctx: Context, calendar: CalDavCalendar): string {
		return calendar.calendarId;
	}

	/** Calendars always use the current time (to prevent searching for the newest timeblock), events their syncDate */
	getETag(_ctx: Context, item: CalDavCalendar | CalDavEvent): string {
		return "synctoken" in item ? `"${Date.now()}"` : `"${item.syncDate}"`;
	}

	private eventsQuery(user: CalDavUser, calendarId: string, fullData: boolean) {
		return this.db
			.selectFrom("SyncEntry")
			.select(fullData ? ["syncIdHash as eventId", "syncDate", "ics"] : ["syncIdHash as eventId", "syncDate"])
			.where("userId", "=", user.userId)
			.where("tableName", "=", TIMEBLOCK_TABLE)
			.where("projectIdHash", "=", calendarId)
			.where("ics", "is not", null);
	}

	async getEventsForCalendar(_ctx: Context, { calendarId, user, fullData, showDeleted, syncToken }: CalendarQuery): Promise<CalDavEvent[]> {
		const since = parseSyncToken(syncToken);
		let query = this.eventsQuery(user, calendarId, !!fullData);
		if(since !== undefined) {
			query = query.where("syncDate", ">", since);
		}
		const events: CalDavEvent[] = await query.execute();

		if(showDeleted && since !== undefined) {
			const deletions = await this.db
				.selectFrom("Deletion")
				.select(["syncIdHash", "syncDate", "deleteDate"])
				.where("userId", "=", user.userId)
				.where("tableName", "=", TIMEBLOCK_TABLE)
				.where("projectIdHash", "=", calendarId)
				.where("syncDate", ">", since)
				.execute();
			for(const deletion of deletions) {
				events.push({ eventId: deletion.syncIdHash, syncDate: deletion.syncDate, deleted_at: deletion.deleteDate || deletion.syncDate });
			}
		}
		return events;
	}

	/** Recurring events make filtering by date complicated, so all events are returned (clients accept a superset) */
	async getEventsByDate(ctx: Context, query: CalendarQuery): Promise<CalDavEvent[]> {
		return this.getEventsForCalendar(ctx, query);
	}

	async getEvent(_ctx: Context, { eventId, calendarId, user }: EventQuery): Promise<CalDavEvent | undefined> {
		return this.eventsQuery(user, calendarId, true)
			.where("syncIdHash", "=", toSyncIdHash(eventId))
			.executeTakeFirst();
	}

	/** Converts a {@link CalDavError} into a response with its status */
	private async handleErrors<T>(ctx: Context, action: () => Promise<T>): Promise<T> {
		try {
			return await action();
		} catch(error) {
			if(error instanceof CalDavError) {
				ctx.throw(error.status, error.message);
			}
			throw error;
		}
	}

	/**
	 * Creates or updates the timeblock of the event in the request body.
	 * caldav-adapter only finds existing events in the same calendar, so moving an event from another calendar
	 * (which clients usually do by creating it in the new and deleting it in the old calendar) ends up here as well.
	 */
	async writeEvent(ctx: Context, { eventId, calendarId, user }: EventQuery): Promise<CalDavEvent> {
		if(!(await this.getCalendar(ctx, { calendarId, user }))) {
			ctx.throw(404, "Calendar not found");
		}
		const syncIdHash = toSyncIdHash(eventId);
		return this.handleErrors(ctx, async () => {
			const event = parseTimeblockIcs((ctx.request as { body?: unknown }).body as string);
			const syncDate = await this.syncService.writeChanges(user.userId, trx =>
				collectEventChanges(trx, user.userId, syncIdHash, calendarId, event));
			return { eventId: syncIdHash, syncDate };
		});
	}

	/** Deletes the timeblock of the event (and its overrides). Events that do not exist (anymore) are ignored */
	async deleteEvent(_ctx: Context, { eventId, calendarId, user }: EventQuery): Promise<void> {
		const syncIdHash = toSyncIdHash(eventId);
		await this.syncService.writeChanges(user.userId, async trx => {
			const event = await trx
				.selectFrom("SyncEntry")
				.select("syncIdHash")
				.where("userId", "=", user.userId)
				.where("tableName", "=", TIMEBLOCK_TABLE)
				.where("projectIdHash", "=", calendarId)
				.where("syncIdHash", "=", syncIdHash)
				.where("ics", "is not", null)
				.executeTakeFirst();
			return event ? collectEventDeletion(trx, user.userId, syncIdHash) : {};
		});
	}

	/** Returns the stored ics of an event, or combines the events of a whole calendar into one ics */
	buildICS(_ctx: Context, events: CalDavEvent | CalDavEvent[]): string {
		if(!Array.isArray(events)) {
			return events.ics ?? "";
		}
		const vcalendar = createVCalendar();
		for(const event of events) {
			if(!event.ics) {
				continue;
			}
			const eventCalendar = new ICAL.Component(ICAL.parse(event.ics));
			for(const vevent of eventCalendar.getAllSubcomponents("vevent")) {
				vcalendar.addSubcomponent(vevent);
			}
		}
		return vCalendarToString(vcalendar);
	}

	/** Callbacks for caldav-adapter */
	get adapterData() {
		return {
			getCalendarsForPrincipal: this.getCalendarsForPrincipal.bind(this),
			getCalendar: this.getCalendar.bind(this),
			getCalendarId: this.getCalendarId.bind(this),
			getETag: this.getETag.bind(this),
			getEventsForCalendar: this.getEventsForCalendar.bind(this),
			getEventsByDate: this.getEventsByDate.bind(this),
			getEvent: this.getEvent.bind(this),
			buildICS: this.buildICS.bind(this),
			createCalendar: calendarsReadOnly,
			updateCalendar: calendarsReadOnly,
			deleteCalendar: calendarsReadOnly,
			createEvent: this.writeEvent.bind(this),
			updateEvent: this.writeEvent.bind(this),
			deleteEvent: this.deleteEvent.bind(this),
		};
	}
}
