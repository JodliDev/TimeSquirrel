import ICAL from "ical.js";
import { DateTime } from "luxon";

/**
 * Bump whenever the generated iCalendar output changes, so existing CalDavEntry rows get regenerated
 */
export const RENDER_VERSION = 4;

export const RECURRENCE_NONE = "none";
export const RECURRENCE_DAILY = "daily";
export const RECURRENCE_WEEKLY = "weekly";

/**
 * Timeblocks have no time zone. Their wall clock times are calculated as if they were in UTC and written as floating times,
 * so calendar apps display them in their local time (like the client does)
 */
export const CALENDAR_ZONE = "UTC";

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

/**
 * Project data that is used for calendar events
 */
export interface CalendarProject {
	syncIdHash: string;
	name: string;
	// CSS color name
	cssColor: string;
}

/**
 * A rendered calendar object resource
 */
export interface CalendarResource {
	syncIdHash: string;
	ics: string;
	rangeStart: number;
	rangeEnd: number | null;
	projectSyncIdHashes: string[];
}

/**
 * Overrides of a timeblock, grouped by the occurrence they replace (see {@link groupOverrides})
 */
export interface OverrideGroups {
	// True when the timeblock is rendered as recurring event, so overrides can become exceptions (RECURRENCE-ID or EXDATE) of it
	isSeries: boolean;
	// Returns true if the timeblock occurs [day] days after its first occurrence
	isOccurrence: (day: number) => boolean;
	// Overrides that replace an occurrence, keyed by the number of days since the first occurrence
	byOccurrence: Map<number, OccurrenceOverrides>;
}

export interface OccurrenceOverrides {
	// The override that is displayed instead of the occurrence (undefined if the occurrence is deleted)
	replacement?: TimeblockPayload;
	// Further non-deletion overrides of the same occurrence (only possible when devices created them at the same time). They are ignored
	others: TimeblockPayload[];
	deletions: TimeblockPayload[];
}

export interface EventTimes {
	start: DateTime;
	end: DateTime;
}

/**
 * Renders every timeblock with its overrides as one calendar object resource.
 * This mirrors how the client displays timeblocks (see `generateOccurrencesForRange()` in the client):
 * - Recurring timeblocks repeat at the same wall clock time
 * - An override replaces the occurrence of its timeblock on the day of its `date` (as RECURRENCE-ID or EXDATE).
 *   The client only creates overrides for existing occurrences, others (and overrides without timeblock) are ignored
 *
 * @param timeblocks All timeblocks of the requested groups (timeblocks and their overrides)
 * @param projects Projects referenced by [timeblocks], keyed by syncIdHash
 */
export function buildCalendarResources(timeblocks: TimeblockPayload[], projects: Map<string, CalendarProject>): CalendarResource[] {
	const overrides = new Map<string, TimeblockPayload[]>();
	for(const timeblock of timeblocks) {
		if(timeblock.overrideFor) {
			const list = overrides.get(timeblock.overrideFor) ?? [];
			list.push(timeblock);
			overrides.set(timeblock.overrideFor, list);
		}
	}
	return timeblocks
		.filter(timeblock => !timeblock.overrideFor)
		.map(timeblock => buildResource(timeblock, overrides.get(timeblock.syncIdHash) ?? [], projects))
		.filter(resource => !!resource);
}

/**
 * Groups the [overrides] of [timeblock] by the occurrence they replace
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
	// Newest first, so the newest override of an occurrence is its replacement
	for(const entry of [...overrides].sort((a, b) => b.lastChange - a.lastChange)) {
		const day = daysBetween(timeblock.date, entry.date);
		if(!isOccurrence(day)) {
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
	return { isSeries: isRecurring && isOccurrence(0), isOccurrence, byOccurrence };
}

function buildResource(timeblock: TimeblockPayload, overrides: TimeblockPayload[], projects: Map<string, CalendarProject>): CalendarResource | null {
	const groups = groupOverrides(timeblock, overrides);
	const firstTimes = getEventTimes(timeblock, 0);
	if(!groups.isSeries) {
		// Recurring timeblocks whose recurrence ends before their first occurrence are not displayed by the client
		if(!groups.isOccurrence(0)) {
			return null;
		}
		return createResource(timeblock, [createEvent(timeblock, timeblock.syncIdHash, firstTimes, projects)], [timeblock], firstTimes.start, firstTimes.end);
	}

	const recurrence = timeblock.recurrence.toLowerCase();
	const lastDay = timeblock.endRecurrence != null ? daysBetween(timeblock.date, timeblock.endRecurrence) : null;
	const exDates: DateTime[] = [];
	const exceptions: ICAL.Component[] = [];
	const usedEntries = [timeblock];
	let rangeStart = firstTimes.start;
	let rangeEnd: DateTime | null = lastDay != null ? getEventTimes(timeblock, lastDay).end : null;
	for(const [day, group] of [...groups.byOccurrence].sort(([a], [b]) => a - b)) {
		const recurrenceId = getEventTimes(timeblock, day).start;
		const replacement = group.replacement;
		if(!replacement) {
			exDates.push(recurrenceId);
			continue;
		}
		const times = getEventTimes(replacement, 0);
		exceptions.push(createEvent(replacement, timeblock.syncIdHash, times, projects, event => addDateProperty(event, "recurrence-id", recurrenceId)));
		usedEntries.push(replacement);
		rangeStart = DateTime.min(rangeStart, times.start);
		rangeEnd = rangeEnd && DateTime.max(rangeEnd, times.end);
	}

	const mainEvent = createEvent(timeblock, timeblock.syncIdHash, firstTimes, projects, event => {
		event.addPropertyWithValue("rrule", ICAL.Recur.fromData({
			freq: recurrence === RECURRENCE_DAILY ? "DAILY" : "WEEKLY",
			// UNTIL has to be floating as well, as DTSTART is floating (RFC 5545 section 3.3.10)
			until: lastDay != null ? toFloatingTime(getEventTimes(timeblock, lastDay).start) : undefined,
		}));
		exDates.forEach(date => addDateProperty(event, "exdate", date));
	});
	return createResource(timeblock, [mainEvent, ...exceptions], usedEntries, rangeStart, rangeEnd);
}

/**
 * Returns the number of days between two `date` values of timeblocks
 */
export function daysBetween(from: string, to: string): number {
	return DateTime.fromISO(to, { zone: CALENDAR_ZONE }).diff(DateTime.fromISO(from, { zone: CALENDAR_ZONE }), "days").days;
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
 * Returns start and end of the occurrence of [entry] that is [day] days after its first occurrence (in {@link CALENDAR_ZONE})
 */
export function getEventTimes(entry: Pick<TimeblockPayload, "date" | "startTime" | "endTime">, day: number): EventTimes {
	const start = DateTime.fromISO(`${entry.date}T${entry.startTime}`, { zone: CALENDAR_ZONE }).plus({ days: day });
	let end = DateTime.fromISO(`${entry.date}T${entry.endTime}`, { zone: CALENDAR_ZONE }).plus({ days: day });
	if(end <= start) {
		end = end.plus({ days: 1 });
	}
	return { start, end };
}

function createResource(
	timeblock: TimeblockPayload,
	events: ICAL.Component[],
	entries: TimeblockPayload[],
	rangeStart: DateTime,
	rangeEnd: DateTime | null,
): CalendarResource {
	return {
		syncIdHash: timeblock.syncIdHash,
		ics: createCalendar(events).toString() + "\r\n",
		rangeStart: rangeStart.toMillis(),
		rangeEnd: rangeEnd?.toMillis() ?? null,
		projectSyncIdHashes: [...new Set(entries.map(entry => entry.projectId))],
	};
}

function createCalendar(events: ICAL.Component[]): ICAL.Component {
	const calendar = new ICAL.Component("vcalendar");
	calendar.addPropertyWithValue("version", "2.0");
	calendar.addPropertyWithValue("prodid", "-//TimeSquirrel//CalDAV//EN");
	calendar.addPropertyWithValue("calscale", "GREGORIAN");
	events.forEach(event => calendar.addSubcomponent(event));
	return calendar;
}

/**
 * Combines multiple calendar object resources into one calendar (e.g. to export the whole calendar)
 */
export function mergeCalendars(icsList: string[]): string {
	const events = icsList.flatMap(ics => new ICAL.Component(ICAL.parse(ics)).getAllSubcomponents("vevent"));
	return createCalendar(events).toString() + "\r\n";
}

function createEvent(
	entry: TimeblockPayload,
	uid: string,
	times: EventTimes,
	projects: Map<string, CalendarProject>,
	addProperties?: (event: ICAL.Component) => void,
): ICAL.Component {
	const lastChange = ICAL.Time.fromJSDate(new Date(entry.lastChange || 0), true);
	const project = projects.get(entry.projectId);
	const event = new ICAL.Component("vevent");
	event.addPropertyWithValue("uid", uid);
	event.addPropertyWithValue("dtstamp", lastChange);
	event.addPropertyWithValue("last-modified", lastChange);
	addDateProperty(event, "dtstart", times.start);
	addDateProperty(event, "dtend", times.end);
	event.addPropertyWithValue("summary", [project?.name, entry.description].filter(part => !!part).join(" - "));
	if(project) {
		event.addPropertyWithValue("categories", project.name);
		if(project.cssColor) {
			event.addPropertyWithValue("color", project.cssColor);
		}
	}
	addProperties?.(event);
	return event;
}

function toFloatingTime(date: DateTime): ICAL.Time {
	return ICAL.Time.fromData({
		year: date.year,
		month: date.month,
		day: date.day,
		hour: date.hour,
		minute: date.minute,
		second: date.second,
		isDate: false,
	});
}

function addDateProperty(event: ICAL.Component, name: string, date: DateTime): void {
	event.addPropertyWithValue(name, toFloatingTime(date));
}
