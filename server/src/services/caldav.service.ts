import { Inject, Injectable } from "@nestjs/common";
import ICAL from "ical.js";
import { AliasedExpression, ExpressionBuilder, Kysely, SelectQueryBuilder, Transaction } from "kysely";
import { Context } from "koa";
import { KyselyDatabase } from "../database/definitions";
import { SessionService, SessionStatus } from "./session.service";
import { PROJECT_TABLE, SyncService, TASK_TABLE, TIMEBLOCK_TABLE } from "./sync.service";
import { parseTimeblockIcs } from "../caldav/timeblock-ics";
import { CalDavError, createVCalendar, parseVCalendar, vCalendarToString } from "../caldav/ics";
import { collectTaskChanges, collectTaskDeletion, parseTaskIcs, TaskPayload } from "../caldav/task-ics";
import { collectEventChanges, collectEventDeletion } from "../caldav/timeblock-changes";
import {
	argbToHex,
	CalendarValues, calendarValuesToPayload,
	bundleCalendarDeletion,
	ProjectPayload,
} from "../caldav/calendar-changes";
import { createHash, randomUUID } from "node:crypto";
import { SyncPermissionError, type SyncChanges } from "./sync.service";
import { inScope, UserScope, visibleTo } from "../auth/scope";
import { RateLimitService } from "./rate-limit.service";
import { normalizeIp } from "@nestjs/throttler";
import type { Request } from "express";

/** Sync tokens need to be URIs (RFC 6578). The part after the prefix is the time of the sync */
const SYNC_TOKEN_PREFIX = "http://timesquirrel/ns/sync/";

type ComponentType = "VEVENT" | "VTODO";

const SUPPORTED_COMPONENT_TYPES = ["VEVENT", "VTODO"];

function tablesForComponentType(componentType?: string | null): string [] {
	switch(componentType?.toUpperCase()) {
		case "VEVENT":
			return [TIMEBLOCK_TABLE];
		case "VTODO":
			return [TASK_TABLE];
		default:
			return [TIMEBLOCK_TABLE, TASK_TABLE];
	}
}


function componentTypeExpression(eb: ExpressionBuilder<KyselyDatabase, keyof KyselyDatabase>): AliasedExpression<ComponentType, "componentType"> {
	return eb.case()
		.when("tableName", "=", TIMEBLOCK_TABLE).then("VEVENT")
		.else("VTODO")
		.end().as("componentType") as AliasedExpression<ComponentType, "componentType">
}

/** The team of the user is part of it, so team calendars can be shown */
export interface CalDavUser extends UserScope {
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
	/** Used by caldav-adapter for the content type of the event */
	componentType: ComponentType;
	ics?: string | null;
	deleted_at?: number;
}

interface CalendarQuery {
	calendarId: string;
	user: CalDavUser;
	fullData?: boolean;
	showDeleted?: boolean;
	syncToken?: string | null;
	/** Set by caldav-adapter if the client only requests events or todos */
	componentType?: string | null;
}

interface EventQuery {
	eventId: string;
	calendarId: string;
	user: CalDavUser;
}

/** Same as `deriveSyncIdHash()` of the client (see `client/lib/methods.dart`) */
export function deriveSyncIdHash(parentSyncIdHash: string, key: string): string {
	return createHash("sha256").update(`${parentSyncIdHash}|${key}`).digest("hex");
}

function parseSyncToken(syncToken?: string | null): number | undefined {
	if(!syncToken?.startsWith(SYNC_TOKEN_PREFIX)) {
		return undefined;
	}
	const time = Number(syncToken.slice(SYNC_TOKEN_PREFIX.length));
	return Number.isFinite(time) ? time : undefined;
}

/** Event ids are the syncIdHash of the timeblock or task. Clients usually add `.ics` to them */
function toSyncIdHash(eventId: string): string {
	return eventId.endsWith(".ics") ? eventId.slice(0, -4) : eventId;
}

/**
 * Data layer for caldav-adapter. Every project is a calendar, every timeblock with an ics is an event and every task is a vtodo.
 * Calendars and events can be created, changed and deleted (and are synced to the clients like changes of other devices).
 */
const FAILED_LOGIN_ACTION = "caldavFailedLogin";
/** How many failed CalDav logins an IP can have within {@link FAILED_LOGIN_WINDOW_MS} */
export const MAX_FAILED_LOGINS_PER_WINDOW = 20;
export const FAILED_LOGIN_WINDOW_MS = 10 * 60 * 1000;

@Injectable()
export class CalDavService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;

	@Inject(SessionService)
	private readonly sessionService: SessionService;

	@Inject(SyncService)
	private readonly syncService: SyncService;

	@Inject(RateLimitService)
	private readonly rateLimit: RateLimitService;
	
	constructor(db: Kysely<KyselyDatabase>, sessionService: SessionService, syncService: SyncService, rateLimit: RateLimitService) {
		this.db = db;
		this.sessionService = sessionService;
		this.syncService = syncService;
		this.rateLimit = rateLimit;
	}

	/**
	 * Username is the userId, password is the token of a CalDav session.
	 * After {@link MAX_FAILED_LOGINS_PER_WINDOW} failed logins of an IP, all its logins fail for {@link FAILED_LOGIN_WINDOW_MS}.
	 * Successful logins are not counted, since CalDav clients send many requests.
	 */
	async authenticate(ctx: Context, { username, password, principalId }: { username: string; password: string; principalId?: string }): Promise<CalDavUser | null> {
		// ctx.req is the request of Express (see CalDavServer), whose ip respects TRUST_PROXY (unlike the ip of Koa)
		const ip = normalizeIp((ctx.req as unknown as Request).ip ?? "");
		if(this.rateLimit.isBlocked(FAILED_LOGIN_ACTION, ip)) {
			return null;
		}
		const userId = Number(username);
		const { status, teamId, permissions } = Number.isInteger(userId) && (!principalId || principalId === username)
			? await this.sessionService.checkSession(userId, password, true)
			: { status: SessionStatus.Invalid };
		// Correct credentials of an account whose cloud sync was not paid for are no failed login
		if(status === SessionStatus.Invalid) {
			await this.rateLimit.consume(FAILED_LOGIN_ACTION, ip, MAX_FAILED_LOGINS_PER_WINDOW, FAILED_LOGIN_WINDOW_MS);
		}
		// Responds with Unauthorized if the cloud sync was not paid for
		if(status !== SessionStatus.Valid) {
			return null;
		}
		return { userId, teamId, permissions, principalId: username, principalName: username };
	}

	/** Own projects and the projects of the team of [user] */
	private calendarsQuery(user: CalDavUser) {
		return this.db
			.selectFrom("SyncEntry")
			.select(["syncIdHash", "payload", "teamId"])
			.where(visibleTo(user))
			.where("tableName", "=", PROJECT_TABLE);
	}

	/** The project of [calendarId] and its team, or undefined if it does not exist */
	private async loadProject(user: CalDavUser, calendarId: string): Promise<{ project: ProjectPayload, teamId: number | null } | undefined> {
		const entry = await this.calendarsQuery(user)
			.where("syncIdHash", "=", calendarId)
			.executeTakeFirst();
		return entry && { project: JSON.parse(entry.payload) as ProjectPayload, teamId: entry.teamId };
	}

	private toCalendar(calendarId: string, project: ProjectPayload): CalDavCalendar {
		return {
			calendarId,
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
		return entries.map(entry => this.toCalendar(entry.syncIdHash, JSON.parse(entry.payload) as ProjectPayload));
	}

	async getCalendar(_ctx: Context, { calendarId, user }: { calendarId: string; user: CalDavUser }): Promise<CalDavCalendar | undefined> {
		const entry = await this.loadProject(user, calendarId);
		return entry && this.toCalendar(calendarId, entry.project);
	}

	getCalendarId(_ctx: Context, calendar: CalDavCalendar): string {
		return calendar.calendarId;
	}

	/** Calendars always use the current time (to prevent searching for the newest timeblock), events their syncDate */
	getETag(_ctx: Context, item: CalDavCalendar | CalDavEvent): string {
		return "synctoken" in item ? `"${Date.now()}"` : `"${item.syncDate}"`;
	}

	private eventQuery(user: CalDavUser, calendarId: string, fullData: boolean): SelectQueryBuilder<KyselyDatabase, "SyncEntry", {syncDate: number, ics: string | null, componentType: ComponentType, eventId: string}> {
		return this.db
			.selectFrom("SyncEntry")
			.select((eb) => fullData
				? [
					"syncIdHash as eventId",
					"syncDate",
					"ics",
					componentTypeExpression(eb),
				]
				: [
					"syncIdHash as eventId",
					"syncDate",
					componentTypeExpression(eb),
				])
			.where(visibleTo(user))
			.where("projectIdHash", "=", calendarId)
			.where("ics", "is not", null);
	}

	async getEventsForCalendar(_ctx: Context, { calendarId, user, fullData, showDeleted, syncToken, componentType }: CalendarQuery): Promise<CalDavEvent[]> {
		const since = parseSyncToken(syncToken);
		const tables = tablesForComponentType(componentType);
		let query = this.eventQuery(user, calendarId, !!fullData)
			.where("tableName", "in", tables);
		if(since) {
			query = query.where("syncDate", ">", since);
		}
		const events: CalDavEvent[] = await query.execute();

		if(showDeleted && since !== undefined) {
			const deletions = await this.db
				.selectFrom("Deletion")
				.select((eb) =>
					["syncIdHash as eventId", "syncDate", "deleteDate as deleted_at", componentTypeExpression(eb)])
				.where(visibleTo(user))
				.where("tableName", "in", tables)
				.where("projectIdHash", "=", calendarId)
				.where("syncDate", ">", since)
				.execute();
			for(const deletion of deletions) {
				events.push(deletion);
			}
		}
		return events;
	}

	/** Recurring events make filtering by date complicated, so all events are returned (clients accept a superset) */
	async getEventsByDate(ctx: Context, query: CalendarQuery): Promise<CalDavEvent[]> {
		return this.getEventsForCalendar(ctx, query);
	}

	async getEvent(_ctx: Context, { eventId, calendarId, user }: EventQuery): Promise<CalDavEvent | undefined> {
		return await this.eventQuery(user, calendarId, true)
			.where("syncIdHash", "=", toSyncIdHash(eventId))
			.executeTakeFirst();
	}

	/** The table of the existing entry [syncIdHash] (of any table) */
	private async loadTableName(db: Kysely<KyselyDatabase>, user: CalDavUser, syncIdHash: string): Promise<string | undefined> {
		return (await this.loadEntry(db, user, syncIdHash))?.tableName;
	}

	/** Returns the table and the payload of the entry [syncIdHash] that [user] can see, if it exists */
	private async loadEntry(db: Kysely<KyselyDatabase>, user: CalDavUser, syncIdHash: string): Promise<{ tableName: string; payload: string } | undefined> {
		return await db
			.selectFrom("SyncEntry")
			.select(["tableName", "payload"])
			.where(inScope(user))
			.where("syncIdHash", "=", syncIdHash)
			.executeTakeFirst();
	}

	/**
	 * Converts a {@link CalDavError} into a response with its status
	 * and a {@link SyncPermissionError} (e.g. a member changing an event of another member) into 403.
	 */
	private async handleErrors<T>(ctx: Context, action: () => Promise<T>): Promise<T> {
		try {
			return await action();
		} catch(error) {
			if(error instanceof CalDavError) {
				ctx.throw(error.status, error.message);
			}
			if(error instanceof SyncPermissionError) {
				ctx.throw(403, error.message);
			}
			throw error;
		}
	}

	/**
	 * Writes the changes returned by [collectChanges] in one transaction (see {@link SyncService.writeChanges})
	 * and converts a {@link CalDavError} into a response with its status.
	 * @returns The syncDate of the written changes
	 */
	private async writeChanges(
		ctx: Context,
		user: CalDavUser,
		collectChanges: (trx: Transaction<KyselyDatabase>) => Promise<SyncChanges>
	): Promise<number> {
		return this.handleErrors(ctx, () => this.syncService.writeTransaction(async (write) => {
			const changes = await collectChanges(write.trx);
			return await this.syncService.writeChanges(write, user, changes);
		}));
	}

	/** Creates a project for the calendar of the request url (MKCALENDAR) */
	async createCalendar(ctx: Context, values: CalendarValues & { calendarId?: string; supportedComponents?: string[] }): Promise<CalDavCalendar> {
		const user = ctx.state.user as CalDavUser;
		if(values.supportedComponents?.some(component => !SUPPORTED_COMPONENT_TYPES.includes(component.toUpperCase()))) {
			// RFC 4791 section 5.3.1.1: supported-calendar-component
			ctx.throw(403, "Calendars only support events and todos");
		}
		const calendarId = values.calendarId ?? randomUUID();
		
		const existing = await this.db
			.selectFrom("SyncEntry")
			.select(["syncIdHash"])
			.where("syncIdHash", "=", calendarId)
			.executeTakeFirst();
		if(existing) {
			// RFC 4791 section 5.3.1.1: resource-must-be-null
			ctx.throw(405, "The calendar id is already in use");
		}
		await this.writeChanges(ctx, user, async () => calendarValuesToPayload(calendarId, values));
		return (await this.getCalendar(ctx, { calendarId, user }))!;
	}

	/**
	 * Changes name and / or color of the project of the calendar (PROPPATCH).
	 * Replacing a whole calendar (PUT without event id, which has no [updates]) is not supported.
	 */
	async updateCalendar(ctx: Context, { calendarId, user, updates }: { calendarId: string; user: CalDavUser; updates?: CalendarValues }): Promise<CalDavCalendar> {
		if(!updates) {
			ctx.throw(403, "Calendars can only be changed via PROPPATCH");
		}
		const entry = await this.loadProject(user, calendarId);
		if(!entry) {
			ctx.throw(404, "Calendar not found");
		}
		await this.writeChanges(ctx, user, async () => calendarValuesToPayload(calendarId, updates, entry.project));
		return (await this.getCalendar(ctx, { calendarId, user }))!;
	}

	/** Deletes the project of the calendar and everything that belongs to it */
	async deleteCalendar(ctx: Context, { calendarId, user }: { calendarId: string; user: CalDavUser }): Promise<void> {
		await this.writeChanges(ctx, user, async () => bundleCalendarDeletion(calendarId));
	}

	/**
	 * Creates or updates the timeblock (VEVENT) or task (VTODO) of the object in the request body.
	 */
	async writeEvent(ctx: Context, { eventId, calendarId, user }: EventQuery): Promise<CalDavEvent> {
		const project = await this.loadProject(user, calendarId);
		if(!project) {
			ctx.throw(404, "Calendar not found");
		}
		const isTeam = project.teamId !== null;
		const syncIdHash = toSyncIdHash(eventId);
		let componentType: ComponentType = "VEVENT";
		const syncDate = await this.writeChanges(ctx, user, async (trx) => {
			const vcalendar = parseVCalendar((ctx.request as { body?: unknown }).body as string);
			if(!vcalendar.getFirstSubcomponent("vtodo")) {
				return await collectEventChanges(trx, user, syncIdHash, calendarId, isTeam, parseTimeblockIcs(vcalendar));
			}
			componentType = "VTODO";
			const existing = await this.loadEntry(trx, user, syncIdHash);
			if(existing && existing.tableName !== TASK_TABLE) {
				throw new CalDavError(409, "The event id is already in use");
			}
			const existingPayload = existing ? JSON.parse(existing.payload) as TaskPayload : undefined;
			return collectTaskChanges(syncIdHash, calendarId, isTeam, parseTaskIcs(vcalendar), existingPayload);
		});
		return { eventId: syncIdHash, syncDate, componentType };
	}

	/** Deletes the task or the timeblock (and its overrides) of the event. */
	async deleteEvent(ctx: Context, { eventId, user }: EventQuery): Promise<void> {
		const syncIdHash = toSyncIdHash(eventId);
		await this.writeChanges(ctx, user, async (trx) => {
			return await this.loadTableName(trx, user, syncIdHash) === TASK_TABLE
				? collectTaskDeletion(syncIdHash)
				: await collectEventDeletion(trx, user, syncIdHash);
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
			for(const component of eventCalendar.getAllSubcomponents()) {
				vcalendar.addSubcomponent(component);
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
			createCalendar: this.createCalendar.bind(this),
			updateCalendar: this.updateCalendar.bind(this),
			deleteCalendar: this.deleteCalendar.bind(this),
			createEvent: this.writeEvent.bind(this),
			updateEvent: this.writeEvent.bind(this),
			deleteEvent: this.deleteEvent.bind(this),
		};
	}
}
