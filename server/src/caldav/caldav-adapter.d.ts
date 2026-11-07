/**
 * Type declarations for the parts of caldav-adapter that are used here.
 * The package has no types or API documentation, these were derived from its source (version 9.4.1).
 */
declare module "caldav-adapter" {
	import type { Context, Middleware } from "koa";

	export interface CalDavAdapterUser {
		// Has to be a string, caldav-adapter uses it in paths
		principalId: string;
		// displayname of the principal
		principalName: string;
		email?: string;
	}

	export interface CalDavAdapterCalendar {
		calendarId: string;
		name: string;
		description: string;
		color?: string;
		order?: number;
		// iCalendar object with the VTIMEZONE of the calendar
		timezone: string;
		readonly: boolean;
		// Advertised components (supported-calendar-component-set), both default to true
		has_vevent?: boolean;
		has_vtodo?: boolean;
		// Also used as CTag
		synctoken: string;
	}

	export interface CalDavAdapterEvent {
		eventId: string;
		// Resource path that is used in responses (instead of one constructed from the request url)
		href?: string;
		ical?: string;
		// Set for removed events in sync-collection responses
		deleted_at?: Date | null;
	}

	// Properties of a MKCALENDAR request
	export interface CalDavAdapterNewCalendar {
		// From the request url
		calendarId?: string;
		name?: string;
		description?: string;
		timezone?: string;
		color?: string;
		order?: number;
		supportedComponents?: string[];
	}

	// Properties of a PROPPATCH request. Removed properties are empty strings (or null for the order)
	export interface CalDavAdapterCalendarUpdates {
		name?: string;
		description?: string;
		timezone?: string;
		color?: string;
		order?: number | null;
	}

	interface Query<TUser> {
		principalId: string;
		calendarId: string;
		user: TUser;
	}

	export interface CalDavAdapterData<TUser, TCalendar, TEvent> {
		getCalendarId(ctx: Context, calendar: TCalendar): string;
		getCalendar(ctx: Context, query: Query<TUser>): Promise<TCalendar | null>;
		getCalendarsForPrincipal(ctx: Context, query: Omit<Query<TUser>, "calendarId">): Promise<TCalendar[]>;
		getEventsForCalendar(ctx: Context, query: Query<TUser> & CalendarEventQuery): Promise<TEvent[]>;
		getEventsByDate(ctx: Context, query: Query<TUser> & CalendarDateQuery): Promise<TEvent[]>;
		getEvent(ctx: Context, query: Query<TUser> & { eventId: string }): Promise<TEvent | null>;
		getETag(ctx: Context, item: TCalendar | TEvent): string;
		buildICS(ctx: Context, events: TEvent | TEvent[], calendar: TCalendar): Promise<string>;
		createEvent(ctx: Context, query: Query<TUser> & { eventId: string }): Promise<TEvent>;
		updateEvent(ctx: Context, query: Query<TUser> & { eventId: string }): Promise<TEvent>;
		deleteEvent(ctx: Context, query: Query<TUser> & { eventId: string }): Promise<void>;
		// The user is in `ctx.state.user`
		createCalendar(ctx: Context, calendar: CalDavAdapterNewCalendar): Promise<TCalendar>;
		// [updates] is only set for PROPPATCH requests (not for PUT requests on the calendar)
		updateCalendar(ctx: Context, query: Query<TUser> & { updates?: CalDavAdapterCalendarUpdates }): Promise<TCalendar>;
		deleteCalendar(ctx: Context, query: Query<TUser>): Promise<void>;
	}
	
	export interface CalendarEventQuery {
		fullData?: boolean;
		componentType?: string;
		// Only set for sync-collection reports
		showDeleted?: boolean;
		syncToken?: string | null;
	}
	
	export interface CalendarDateQuery {
		start: Date | null;
		end: Date | null;
		fullData?: boolean;
		componentType?: string;
	}

	export interface CalDavAdapterOptions<TUser, TCalendar, TEvent> {
		caldavRoot?: string;
		calendarRoot?: string;
		principalRoot?: string;
		authRealm?: string;
		logEnabled?: boolean;
		authenticate(ctx: Context, credentials: { username: string; password: string; principalId?: string }): Promise<TUser | null>;
		data: CalDavAdapterData<TUser, TCalendar, TEvent>;
	}

	export default function caldavAdapter<
		TUser extends CalDavAdapterUser,
		TCalendar extends CalDavAdapterCalendar,
		TEvent extends CalDavAdapterEvent,
	>(options: CalDavAdapterOptions<TUser, TCalendar, TEvent>): Middleware;
}
