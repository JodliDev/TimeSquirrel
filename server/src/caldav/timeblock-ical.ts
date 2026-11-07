import ICAL from "ical.js";
import { addDays, isOccurrence, isRecurring, RECURRENCE_DAILY, TimeblockPayload } from "./timeblock";

/**
 * A timeblock with its stored VEVENT (see {@link buildTimeblockEvent})
 */
export interface StoredTimeblock {
	payload: TimeblockPayload;
	// Null if it was not generated yet
	ics: string | null;
}

/**
 * Builds the VEVENT of [timeblock] alone (without its overrides), as it is stored in `SyncEntry.ics`.
 * - All times are floating (without time zone), so they are displayed in the local time of the calendar app
 * - The summary is the description. Without a description, the project name is added when loading the event (see {@link buildResourceEvents})
 * - Recurring timeblocks get an RRULE and an EXDATE for each of their exceptionDates
 * - Overrides are a single event with their own UID. They are attached to their recurring timeblock when loading (see {@link buildResourceEvents})
 */
export function buildTimeblockEvent(timeblock: TimeblockPayload): string {
	const lastChange = ICAL.Time.fromJSDate(new Date(timeblock.lastChange || 0), true);
	const start = toFloatingTime(timeblock.date, timeblock.startTime);
	const end = toFloatingTime(timeblock.date, timeblock.endTime);

	const event = new ICAL.Component("vevent");
	event.addPropertyWithValue("uid", timeblock.syncIdHash);
	event.addPropertyWithValue("dtstamp", lastChange);
	event.addPropertyWithValue("last-modified", lastChange);
	event.addPropertyWithValue("dtstart", start);
	// DTEND has to be after DTSTART. Without it, the event has no duration (RFC 5545 section 3.6.1)
	if(end.compare(start) > 0) {
		event.addPropertyWithValue("dtend", end);
	}
	if(timeblock.description) {
		event.addPropertyWithValue("summary", timeblock.description);
	}

	if(isRecurring(timeblock)) {
		event.addPropertyWithValue("rrule", ICAL.Recur.fromData({
			freq: timeblock.recurrence.toLowerCase() === RECURRENCE_DAILY ? "DAILY" : "WEEKLY",
			// UNTIL has to be floating as well, as DTSTART is floating (RFC 5545 section 3.3.10)
			until: timeblock.endRecurrence ? toFloatingTime(timeblock.endRecurrence, timeblock.startTime) : undefined,
		}));
		for(const day of timeblock.exceptionDates ?? []) {
			event.addPropertyWithValue("exdate", toFloatingTime(day, timeblock.startTime));
		}
	}
	return event.toString();
}

/**
 * Builds the VEVENTs of a calendar object resource: [timeblock] with its [overrides] (that have the same project) as exceptions.
 * Overrides get the UID of [timeblock] and a RECURRENCE-ID for the occurrence they replace.
 * If that day is not an occurrence of [timeblock], it is added as RDATE, as the client shows overrides in any case.
 * Events without description get [projectName] as summary.
 *
 * @return The VEVENTs, each ending with a line break
 */
export function buildResourceEvents(timeblock: StoredTimeblock, overrides: StoredTimeblock[], projectName: string): string {
	const main = parseEvent(timeblock, projectName);
	const uid = timeblock.payload.syncIdHash;
	const exceptions: ICAL.Component[] = [];
	const days = new Set<string>();
	// Newest overrides first. The client does not create multiple overrides for the same day. If it happens anyway, the newest one is used
	const sortedOverrides = [...overrides].sort((a, b) => (b.payload.lastChange ?? 0) - (a.payload.lastChange ?? 0));

	for(const override of sortedOverrides) {
		const day = override.payload.date;
		if(days.has(day)) {
			continue;
		}
		days.add(day);
		const recurrenceId = toFloatingTime(day, timeblock.payload.startTime);
		for(const exDate of main.getAllProperties("exdate")) {
			if((exDate.getFirstValue() as ICAL.Time).compare(recurrenceId) === 0) {
				main.removeProperty(exDate);
			}
		}
		if(!isOccurrence(timeblock.payload, day)) {
			main.addPropertyWithValue("rdate", recurrenceId);
		}

		const exception = parseEvent(override, projectName);
		exception.updatePropertyWithValue("uid", uid);
		exception.addPropertyWithValue("recurrence-id", recurrenceId);
		exceptions.push(exception);
	}

	return [main, ...exceptions].map(event => event.toString() + "\r\n").join("");
}

/**
 * Returns the range of days (YYYY-MM-DD) of all occurrences of [timeblock] and its [overrides].
 * The end is null if [timeblock] recurs indefinitely.
 */
export function getResourceDays(timeblock: TimeblockPayload, overrides: TimeblockPayload[]): { start: string; end: string | null } {
	let start = timeblock.date;
	let end: string | null = isRecurring(timeblock) ? (timeblock.endRecurrence ?? null) : timeblock.date;
	for(const override of overrides) {
		if(override.date < start) {
			start = override.date;
		}
		if(end !== null && override.date > end) {
			end = override.date;
		}
	}
	return { start, end };
}

/**
 * Returns true if the days of a resource (see {@link getResourceDays}) overlap the given range.
 * The range is extended by a day in both directions, as the floating times of the events do not have a time zone.
 */
export function overlapsRange(days: { start: string; end: string | null }, rangeStart: string | null, rangeEnd: string | null): boolean {
	return (rangeEnd === null || days.start <= addDays(rangeEnd, 1))
		&& (rangeStart === null || days.end === null || days.end >= addDays(rangeStart, -1));
}

/**
 * Returns a calendar with the given VEVENTs (as returned by {@link buildResourceEvents})
 */
export function wrapCalendar(events: string): string {
	return "BEGIN:VCALENDAR\r\n"
		+ "VERSION:2.0\r\n"
		+ "PRODID:-//TimeSquirrel//CalDAV//EN\r\n"
		+ "CALSCALE:GREGORIAN\r\n"
		+ events
		+ "END:VCALENDAR\r\n";
}

function parseEvent(timeblock: StoredTimeblock, projectName: string): ICAL.Component {
	const event = ICAL.Component.fromString(timeblock.ics ?? buildTimeblockEvent(timeblock.payload));
	if(!event.hasProperty("summary")) {
		event.addPropertyWithValue("summary", projectName);
	}
	return event;
}

/**
 * Returns the wall clock time [time] (HH:mm) on [day] (YYYY-MM-DD) as floating time
 */
function toFloatingTime(day: string, time: string): ICAL.Time {
	const [year, month, date] = day.split("-").map(Number);
	const [hour, minute] = time.split(":").map(Number);
	return ICAL.Time.fromData({ year, month, day: date, hour, minute, second: 0, isDate: false });
}
