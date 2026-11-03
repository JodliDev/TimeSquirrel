import ICAL from "ical.js";
import { DateTime } from "luxon";
import { CalendarProject } from "./project";
import { daysBetween, EventTimes, getEventTimes, groupOverrides, RECURRENCE_DAILY, TimeblockPayload } from "./timeblock";

/**
 * The VEVENT of a timeblock or override. VEVENTs with the same resourceId form one calendar object resource
 * in the calendar of their project (see {@link wrapCalendar})
 */
export interface TimeblockEvent {
	syncIdHash: string;
	// Name of the resource (the syncIdHash of the timeblock for exceptions), null if the entry is not shown
	resourceId: string | null;
	// The VEVENT (ending with a line break), null if the entry is not shown
	ics: string | null;
	// Range of all occurrences, as if their floating times were in UTC. Null if not shown
	rangeStart: number | null;
	// Null means the event recurs indefinitely (or is not shown)
	rangeEnd: number | null;
}

/**
 * Renders the VEVENT of every timeblock and override in [timeblocks] (one result per entry, in the same order).
 * This mirrors how the client displays timeblocks (see `generateOccurrencesForRange()` in the client):
 * - Recurring timeblocks repeat at the same wall clock time
 * - An override replaces the occurrence of its timeblock on the day of its `date` (as RECURRENCE-ID or EXDATE).
 *   The client only creates overrides for existing occurrences, others (and overrides without timeblock) are not shown
 * - Overrides of another project than their timeblock are excluded from the timeblock (EXDATE)
 *   and become a separate resource in the calendar of their project
 * - Timeblocks of projects that do not exist are not shown, the client deletes them together with their project
 *
 * @param timeblocks Complete groups (timeblocks with all their overrides)
 * @param projects Projects referenced by [timeblocks], keyed by syncIdHash
 */
export function buildEvents(timeblocks: TimeblockPayload[], projects: Map<string, CalendarProject>): TimeblockEvent[] {
	const events = new Map<string, TimeblockEvent>();
	const existing = timeblocks.filter(timeblock => projects.has(timeblock.projectId));
	const overrides = new Map<string, TimeblockPayload[]>();
	for(const timeblock of existing) {
		if(timeblock.overrideFor) {
			const list = overrides.get(timeblock.overrideFor) ?? [];
			list.push(timeblock);
			overrides.set(timeblock.overrideFor, list);
		}
	}
	existing
		.filter(timeblock => !timeblock.overrideFor)
		.forEach(timeblock => buildGroupEvents(timeblock, overrides.get(timeblock.syncIdHash) ?? [], projects, events));
	return timeblocks.map(timeblock => events.get(timeblock.syncIdHash)
		?? { syncIdHash: timeblock.syncIdHash, resourceId: null, ics: null, rangeStart: null, rangeEnd: null });
}

/**
 * Adds the events of [timeblock] and its [overrides] that are shown to [events]
 */
function buildGroupEvents(
	timeblock: TimeblockPayload,
	overrides: TimeblockPayload[],
	projects: Map<string, CalendarProject>,
	events: Map<string, TimeblockEvent>,
): void {
	const show = (entry: TimeblockPayload, resourceId: string, event: ICAL.Component, rangeStart: DateTime, rangeEnd: DateTime | null) => {
		events.set(entry.syncIdHash, {
			syncIdHash: entry.syncIdHash,
			resourceId,
			ics: event.toString() + "\r\n",
			rangeStart: rangeStart.toMillis(),
			rangeEnd: rangeEnd?.toMillis() ?? null,
		});
	};
	const groups = groupOverrides(timeblock, overrides);
	const project = projects.get(timeblock.projectId)!;
	const firstTimes = getEventTimes(timeblock, 0);
	if(!groups.isSeries) {
		// Recurring timeblocks whose recurrence ends before their first occurrence are not displayed by the client
		if(groups.isOccurrence(0)) {
			show(timeblock, timeblock.syncIdHash, createEvent(timeblock, timeblock.syncIdHash, firstTimes, project), firstTimes.start, firstTimes.end);
		}
		return;
	}

	const recurrence = timeblock.recurrence.toLowerCase();
	const lastDay = timeblock.endRecurrence != null ? daysBetween(timeblock.date, timeblock.endRecurrence) : null;
	const exDates: DateTime[] = [];
	for(const [day, [override]] of [...groups.byOccurrence].sort(([a], [b]) => a - b)) {
		const recurrenceId = getEventTimes(timeblock, day).start;
		if(override.overrideDeletion) {
			exDates.push(recurrenceId);
			continue;
		}
		const times = getEventTimes(override, 0);
		if(override.projectId !== timeblock.projectId) {
			exDates.push(recurrenceId);
			show(override, override.syncIdHash, createEvent(override, override.syncIdHash, times, projects.get(override.projectId)!), times.start, times.end);
			continue;
		}
		const exception = createEvent(override, timeblock.syncIdHash, times, project, event => addDateProperty(event, "recurrence-id", recurrenceId));
		show(override, timeblock.syncIdHash, exception, times.start, times.end);
	}

	const mainEvent = createEvent(timeblock, timeblock.syncIdHash, firstTimes, project, event => {
		event.addPropertyWithValue("rrule", ICAL.Recur.fromData({
			freq: recurrence === RECURRENCE_DAILY ? "DAILY" : "WEEKLY",
			// UNTIL has to be floating as well, as DTSTART is floating (RFC 5545 section 3.3.10)
			until: lastDay != null ? toFloatingTime(getEventTimes(timeblock, lastDay).start) : undefined,
		}));
		exDates.forEach(date => addDateProperty(event, "exdate", date));
	});
	show(timeblock, timeblock.syncIdHash, mainEvent, firstTimes.start, lastDay != null ? getEventTimes(timeblock, lastDay).end : null);
}

/**
 * Returns a calendar with the given VEVENTs (as returned by {@link buildEvents})
 */
export function wrapCalendar(events: string[]): string {
	return "BEGIN:VCALENDAR\r\n"
		+ "VERSION:2.0\r\n"
		+ "PRODID:-//TimeSquirrel//CalDAV//EN\r\n"
		+ "CALSCALE:GREGORIAN\r\n"
		+ events.join("")
		+ "END:VCALENDAR\r\n";
}

function createEvent(
	entry: TimeblockPayload,
	uid: string,
	times: EventTimes,
	project: CalendarProject,
	addProperties?: (event: ICAL.Component) => void,
): ICAL.Component {
	const lastChange = ICAL.Time.fromJSDate(new Date(entry.lastChange || 0), true);
	const event = new ICAL.Component("vevent");
	event.addPropertyWithValue("uid", uid);
	event.addPropertyWithValue("dtstamp", lastChange);
	event.addPropertyWithValue("last-modified", lastChange);
	addDateProperty(event, "dtstart", times.start);
	addDateProperty(event, "dtend", times.end);
	// The project is the calendar of the event. Without a description, its name is the summary
	event.addPropertyWithValue("summary", entry.description || project.name);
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
