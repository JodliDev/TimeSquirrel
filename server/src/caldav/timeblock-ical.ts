import ICAL from "ical.js";
import { DateTime, IANAZone } from "luxon";
import { tzlib_get_ical_block } from "timezones-ical-library";

/**
 * Bump whenever the generated iCalendar output changes, so existing CalDavEntry rows get regenerated
 */
export const RENDER_VERSION = 3;

export const RECURRENCE_NONE = "none";
export const RECURRENCE_DAILY = "daily";
export const RECURRENCE_WEEKLY = "weekly";

/**
 * Payload of a `timeblocks` SyncEntry (see `client/lib/database/tables.dart`).
 * Days (`YYYY-MM-DD`) and times (`HH:mm`) are wall clock values without a time zone. `lastChange` is a unix timestamp in milliseconds.
 */
export interface TimeblockPayload {
	// Local id of the device that created the entry. The client requires it, but ignores its value
	id?: number;
	syncIdHash: string;
	lastChange: number;
	description?: string | null;
	date: string;
	startTime: string;
	endTime: string;
	recurrence: string;
	endRecurrence?: string | null;
	// syncIdHash of the project
	projectId: string;
	overrideFor?: string | null;
	overrideDeletion?: boolean | null;
}

export interface ProjectPayload {
	id?: number;
	syncIdHash: string;
	lastChange?: number;
	name: string;
	// ARGB value
	color?: number;
}

/**
 * Overrides of a timeblock, split by how they are displayed (see {@link groupOverrides})
 */
export interface OverrideGroups {
	// True when the timeblock is rendered as recurring event, so overrides can become exceptions (RECURRENCE-ID or EXDATE) of it
	isSeries: boolean;
	// Returns true if the timeblock occurs [day] days after its first occurrence
	isOccurrence: (day: number) => boolean;
	// Overrides that replace an occurrence, keyed by the number of days since the first occurrence
	byOccurrence: Map<number, OccurrenceOverrides>;
	// Overrides that do not match any occurrence. The client displays them as additional timeblocks
	unmatched: TimeblockPayload[];
}

export interface OccurrenceOverrides {
	// The override that is displayed instead of the occurrence (undefined if the occurrence is deleted)
	replacement?: TimeblockPayload;
	// Additional non-deletion overrides of the same occurrence. The client displays all of them
	others: TimeblockPayload[];
	deletions: TimeblockPayload[];
}

/**
 * A rendered calendar object resource
 */
export interface CalendarResource {
	syncIdHash: string;
	groupSyncIdHash: string;
	ics: string;
	rangeStart: number;
	rangeEnd: number | null;
	projectSyncIdHashes: string[];
}

interface TimeZoneInfo {
	// Zone used for date calculations
	zone: string;
	// TZID written into the iCalendar data, null for UTC
	tzid: string | null;
	// jCal data of the VTIMEZONE component
	vtimezone: any[] | null;
}

export interface EventTimes {
	start: DateTime;
	end: DateTime;
}

/**
 * Returns true if [timezone] is a time zone that can be used for CalDAV output
 */
export function isValidTimezone(timezone: string): boolean {
	return IANAZone.isValidZone(timezone) && Array.isArray(tzlib_get_ical_block(timezone));
}

/**
 * Returns the zone that is used for date calculations of [timezone] (the time zone setting of a user)
 */
export function getCalendarZone(timezone: string): string {
	return getTimeZoneInfo(timezone).zone;
}

function getTimeZoneInfo(timezone: string): TimeZoneInfo {
	if(timezone && isValidTimezone(timezone)) {
		const [vtimezone, tzidLine] = tzlib_get_ical_block(timezone) as string[];
		const tzid = tzidLine.replace(/^TZID=/, "");
		if(tzid !== "Etc/UTC") {
			return { zone: timezone, tzid, vtimezone: ICAL.parse(vtimezone) };
		}
	}
	return { zone: "UTC", tzid: null, vtimezone: null };
}

/**
 * Splits a list of timeblock payloads into calendar object resources.
 * This mirrors how the client displays timeblocks (see `generateOccurrencesForRange()` in the client):
 * - Recurring timeblocks repeat at the same wall clock time in [timezone]
 * - An override replaces the occurrence of the timeblock it overrides on the day of its `date`.
 *   It becomes part of the resource of its timeblock (as RECURRENCE-ID or EXDATE) when it matches an occurrence
 *   and a standalone resource otherwise.
 *
 * @param timeblocks All timeblocks of the requested groups (timeblocks and their overrides)
 * @param projects Projects referenced by [timeblocks], keyed by syncIdHash
 * @param timezone IANA time zone name of the user. Empty means UTC
 */
export function buildCalendarResources(
	timeblocks: TimeblockPayload[],
	projects: Map<string, ProjectPayload>,
	timezone: string,
): CalendarResource[] {
	const tz = getTimeZoneInfo(timezone);
	const mainTimeblocks = new Map<string, TimeblockPayload>();
	const overrides = new Map<string, TimeblockPayload[]>();
	for(const timeblock of timeblocks) {
		if(timeblock.overrideFor) {
			const list = overrides.get(timeblock.overrideFor) ?? [];
			list.push(timeblock);
			overrides.set(timeblock.overrideFor, list);
		}
		else {
			mainTimeblocks.set(timeblock.syncIdHash, timeblock);
		}
	}

	const resources: CalendarResource[] = [];
	const groupSyncIdHashes = new Set([...mainTimeblocks.keys(), ...overrides.keys()]);
	for(const groupSyncIdHash of groupSyncIdHashes) {
		resources.push(...buildGroup(groupSyncIdHash, mainTimeblocks.get(groupSyncIdHash), overrides.get(groupSyncIdHash) ?? [], projects, tz));
	}
	return resources;
}

/**
 * Splits the [overrides] of [timeblock] by the occurrence they replace
 */
export function groupOverrides(timeblock: TimeblockPayload, overrides: TimeblockPayload[]): OverrideGroups {
	// Occurrences are identified by the number of days since the first occurrence
	const lastDay = timeblock.endRecurrence != null ? daysBetween(timeblock.date, timeblock.endRecurrence) : null;
	const recurrence = timeblock.recurrence.toLowerCase();
	const isRecurring = recurrence === RECURRENCE_DAILY || recurrence === RECURRENCE_WEEKLY;
	const isOccurrence = (day: number) => {
		if(!isRecurring) {
			return day === 0;
		}
		return day >= 0
			&& (lastDay == null || day <= lastDay)
			&& (recurrence === RECURRENCE_DAILY || day % 7 === 0);
	};

	const byOccurrence = new Map<number, OccurrenceOverrides>();
	const unmatched: TimeblockPayload[] = [];
	for(const entry of overrides) {
		const day = daysBetween(timeblock.date, entry.date);
		if(!isOccurrence(day)) {
			unmatched.push(entry);
			continue;
		}
		const group = byOccurrence.get(day) ?? { others: [], deletions: [] };
		if(entry.overrideDeletion) {
			group.deletions.push(entry);
		}
		else if(!group.replacement) {
			group.replacement = entry;
		}
		else {
			group.others.push(entry);
		}
		byOccurrence.set(day, group);
	}
	return { isSeries: isRecurring && isOccurrence(0), isOccurrence, byOccurrence, unmatched };
}

function buildGroup(
	groupSyncIdHash: string,
	timeblock: TimeblockPayload | undefined,
	overrides: TimeblockPayload[],
	projects: Map<string, ProjectPayload>,
	tz: TimeZoneInfo,
): CalendarResource[] {
	const resources: CalendarResource[] = [];
	const addStandalone = (entry: TimeblockPayload) => {
		if(entry.overrideDeletion) {
			return;
		}
		const times = getEventTimes(entry, 0, tz.zone);
		resources.push(createResource(entry.syncIdHash, groupSyncIdHash, [createEvent(entry, entry.syncIdHash, times, projects, tz)], [entry], times.start, times.end, tz));
	};

	if(!timeblock) {
		// The client still displays overrides whose timeblock does not exist (anymore)
		overrides.forEach(addStandalone);
		return resources;
	}

	const groups = groupOverrides(timeblock, overrides);
	groups.unmatched.forEach(addStandalone);

	if(!groups.isSeries) {
		// A single occurrence can not have exceptions in iCalendar, so every override becomes standalone
		const isReplaced = groups.byOccurrence.size > 0 || !groups.isOccurrence(0);
		if(!isReplaced) {
			const times = getEventTimes(timeblock, 0, tz.zone);
			resources.unshift(createResource(timeblock.syncIdHash, groupSyncIdHash, [createEvent(timeblock, timeblock.syncIdHash, times, projects, tz)], [timeblock], times.start, times.end, tz));
		}
		for(const group of groups.byOccurrence.values()) {
			[group.replacement, ...group.others].filter(entry => !!entry).forEach(addStandalone);
		}
		return resources;
	}

	const recurrence = timeblock.recurrence.toLowerCase();
	const lastDay = timeblock.endRecurrence != null ? daysBetween(timeblock.date, timeblock.endRecurrence) : null;
	const firstTimes = getEventTimes(timeblock, 0, tz.zone);
	const exDates: DateTime[] = [];
	const exceptions: ICAL.Component[] = [];
	const usedEntries = [timeblock];
	let rangeStart = firstTimes.start;
	let rangeEnd: DateTime | null = lastDay != null ? getEventTimes(timeblock, lastDay, tz.zone).end : null;
	for(const [day, group] of [...groups.byOccurrence].sort(([a], [b]) => a - b)) {
		const recurrenceId = getEventTimes(timeblock, day, tz.zone).start;
		const replacement = group.replacement;
		if(!replacement) {
			exDates.push(recurrenceId);
			continue;
		}
		// Only one exception per occurrence is allowed. The client displays all of them, so the rest become standalone
		group.others.forEach(addStandalone);

		const times = getEventTimes(replacement, 0, tz.zone);
		exceptions.push(createEvent(replacement, timeblock.syncIdHash, times, projects, tz, event => addDateProperty(event, "recurrence-id", recurrenceId, tz)));
		usedEntries.push(replacement);
		rangeStart = DateTime.min(rangeStart, times.start);
		rangeEnd = rangeEnd && DateTime.max(rangeEnd, times.end);
	}

	const mainEvent = createEvent(timeblock, timeblock.syncIdHash, firstTimes, projects, tz, event => {
		event.addPropertyWithValue("rrule", ICAL.Recur.fromData({
			freq: recurrence === RECURRENCE_DAILY ? "DAILY" : "WEEKLY",
			// UNTIL has to be in UTC when DTSTART has a time zone (RFC 5545 section 3.3.10)
			until: lastDay != null ? toUtcTime(getEventTimes(timeblock, lastDay, tz.zone).start) : undefined,
		}));
		exDates.forEach(date => addDateProperty(event, "exdate", date, tz));
	});
	resources.unshift(createResource(timeblock.syncIdHash, groupSyncIdHash, [mainEvent, ...exceptions], usedEntries, rangeStart, rangeEnd, tz));
	return resources;
}

/**
 * Returns the number of days between two `date` values of timeblocks
 */
export function daysBetween(from: string, to: string): number {
	return DateTime.fromISO(to, { zone: "UTC" }).diff(DateTime.fromISO(from, { zone: "UTC" }), "days").days;
}

/**
 * Formats [date] as `date` value of a timeblock (`YYYY-MM-DD`)
 */
export function toDateValue(date: DateTime): string {
	return date.toFormat("yyyy-MM-dd");
}

/**
 * Formats [date] as time value of a timeblock (`HH:mm`)
 */
export function toTimeValue(date: DateTime): string {
	return date.toFormat("HH:mm");
}

/**
 * Returns start and end of the occurrence of [entry] that is [day] days after its first occurrence.
 * Days are added in [zone], so the wall clock time stays the same (like the client does for recurring timeblocks).
 */
export function getEventTimes(entry: Pick<TimeblockPayload, "date" | "startTime" | "endTime">, day: number, zone: string): EventTimes {
	const start = DateTime.fromISO(`${entry.date}T${entry.startTime}`, { zone }).plus({ days: day });
	let end = DateTime.fromISO(`${entry.date}T${entry.endTime}`, { zone }).plus({ days: day });
	if(end <= start) {
		end = start.set({ hour: end.hour, minute: end.minute }).plus({ days: 1 });
	}
	return { start, end };
}

function createResource(
	syncIdHash: string,
	groupSyncIdHash: string,
	events: ICAL.Component[],
	entries: TimeblockPayload[],
	rangeStart: DateTime,
	rangeEnd: DateTime | null,
	tz: TimeZoneInfo,
): CalendarResource {
	// Components can only have one parent, so every resource gets its own VTIMEZONE
	const calendar = createCalendar(tz.vtimezone ? [new ICAL.Component(structuredClone(tz.vtimezone))] : [], events);
	return {
		syncIdHash,
		groupSyncIdHash,
		ics: calendar.toString() + "\r\n",
		rangeStart: rangeStart.toMillis(),
		rangeEnd: rangeEnd?.toMillis() ?? null,
		projectSyncIdHashes: [...new Set(entries.map(entry => entry.projectId))],
	};
}

function createCalendar(timezones: ICAL.Component[], events: ICAL.Component[]): ICAL.Component {
	const calendar = new ICAL.Component("vcalendar");
	calendar.addPropertyWithValue("version", "2.0");
	calendar.addPropertyWithValue("prodid", "-//TimeSquirrel//CalDAV//EN");
	calendar.addPropertyWithValue("calscale", "GREGORIAN");
	timezones.forEach(timezone => calendar.addSubcomponent(timezone));
	events.forEach(event => calendar.addSubcomponent(event));
	return calendar;
}

/**
 * Returns an iCalendar object containing only the VTIMEZONE of [timezone] (used for the calendar-timezone property).
 * Returns an empty string for UTC.
 */
export function createTimezoneCalendar(timezone: string): string {
	const tz = getTimeZoneInfo(timezone);
	return tz.vtimezone ? createCalendar([new ICAL.Component(tz.vtimezone)], []).toString() + "\r\n" : "";
}

/**
 * Combines multiple calendar object resources into one calendar (e.g. to export the whole calendar)
 */
export function mergeCalendars(icsList: string[]): string {
	const timezones = new Map<string, ICAL.Component>();
	const events: ICAL.Component[] = [];
	for(const ics of icsList) {
		const calendar = new ICAL.Component(ICAL.parse(ics));
		for(const timezone of calendar.getAllSubcomponents("vtimezone")) {
			timezones.set(String(timezone.getFirstPropertyValue("tzid")), timezone);
		}
		events.push(...calendar.getAllSubcomponents("vevent"));
	}
	return createCalendar([...timezones.values()], events).toString() + "\r\n";
}

function createEvent(
	entry: TimeblockPayload,
	uid: string,
	times: EventTimes,
	projects: Map<string, ProjectPayload>,
	tz: TimeZoneInfo,
	addProperties?: (event: ICAL.Component) => void,
): ICAL.Component {
	const lastChange = toUtcTime(DateTime.fromMillis(entry.lastChange || 0));
	const project = projects.get(entry.projectId);
	const event = new ICAL.Component("vevent");
	event.addPropertyWithValue("uid", uid);
	event.addPropertyWithValue("dtstamp", lastChange);
	event.addPropertyWithValue("last-modified", lastChange);
	addDateProperty(event, "dtstart", times.start, tz);
	addDateProperty(event, "dtend", times.end, tz);
	event.addPropertyWithValue("summary", getSummary(entry, projects));
	if(project) {
		event.addPropertyWithValue("categories", project.name);
	}
	addProperties?.(event);
	return event;
}

function getSummary(entry: TimeblockPayload, projects: Map<string, ProjectPayload>): string {
	return [projects.get(entry.projectId)?.name, entry.description]
		.filter(part => !!part)
		.join(" - ");
}

function toUtcTime(date: DateTime): ICAL.Time {
	return ICAL.Time.fromJSDate(date.toJSDate(), true);
}

/**
 * Adds a date-time property in the time zone of [tz] (or in UTC without a time zone)
 */
function addDateProperty(event: ICAL.Component, name: string, date: DateTime, tz: TimeZoneInfo): void {
	if(!tz.tzid) {
		event.addPropertyWithValue(name, toUtcTime(date));
		return;
	}
	const time = ICAL.Time.fromData({
		year: date.year,
		month: date.month,
		day: date.day,
		hour: date.hour,
		minute: date.minute,
		second: date.second,
		isDate: false,
	});
	event.addPropertyWithValue(name, time).setParameter("tzid", tz.tzid);
}
