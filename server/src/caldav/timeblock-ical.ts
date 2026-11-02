import ICAL from "ical.js";
import { DateTime } from "luxon";
import { CalendarProject } from "./project";
import { daysBetween, EventTimes, getEventTimes, groupOverrides, RECURRENCE_DAILY, TimeblockPayload } from "./timeblock";

/**
 * A rendered calendar object resource
 */
export interface CalendarResource {
	// syncIdHash of the project, whose calendar contains the resource
	calendarId: string;
	syncIdHash: string;
	// syncIdHash of the timeblock the resource was generated from
	groupSyncIdHash: string;
	ics: string;
	rangeStart: number;
	rangeEnd: number | null;
}

/**
 * Renders every timeblock with its overrides as calendar object resources in the calendar of its project.
 * This mirrors how the client displays timeblocks (see `generateOccurrencesForRange()` in the client):
 * - Recurring timeblocks repeat at the same wall clock time
 * - An override replaces the occurrence of its timeblock on the day of its `date` (as RECURRENCE-ID or EXDATE).
 *   The client only creates overrides for existing occurrences, others (and overrides without timeblock) are ignored
 * - Overrides of another project than their timeblock are excluded from the timeblock (EXDATE)
 *   and become a separate resource in the calendar of their project
 * - Timeblocks of projects that do not exist are left out, the client deletes them together with their project
 *
 * @param timeblocks All timeblocks of the requested groups (timeblocks and their overrides)
 * @param projects Projects referenced by [timeblocks], keyed by syncIdHash
 */
export function buildCalendarResources(timeblocks: TimeblockPayload[], projects: Map<string, CalendarProject>): CalendarResource[] {
	const existing = timeblocks.filter(timeblock => projects.has(timeblock.projectId));
	const overrides = new Map<string, TimeblockPayload[]>();
	for(const timeblock of existing) {
		if(timeblock.overrideFor) {
			const list = overrides.get(timeblock.overrideFor) ?? [];
			list.push(timeblock);
			overrides.set(timeblock.overrideFor, list);
		}
	}
	return existing
		.filter(timeblock => !timeblock.overrideFor)
		.flatMap(timeblock => buildResources(timeblock, overrides.get(timeblock.syncIdHash) ?? [], projects));
}

function buildResources(timeblock: TimeblockPayload, overrides: TimeblockPayload[], projects: Map<string, CalendarProject>): CalendarResource[] {
	const groups = groupOverrides(timeblock, overrides);
	const project = projects.get(timeblock.projectId)!;
	const firstTimes = getEventTimes(timeblock, 0);
	if(!groups.isSeries) {
		// Recurring timeblocks whose recurrence ends before their first occurrence are not displayed by the client
		if(!groups.isOccurrence(0)) {
			return [];
		}
		const event = createEvent(timeblock, timeblock.syncIdHash, firstTimes, project);
		return [createResource(timeblock, timeblock, [event], firstTimes.start, firstTimes.end)];
	}

	const recurrence = timeblock.recurrence.toLowerCase();
	const lastDay = timeblock.endRecurrence != null ? daysBetween(timeblock.date, timeblock.endRecurrence) : null;
	const exDates: DateTime[] = [];
	const exceptions: ICAL.Component[] = [];
	const otherResources: CalendarResource[] = [];
	let rangeStart = firstTimes.start;
	let rangeEnd: DateTime | null = lastDay != null ? getEventTimes(timeblock, lastDay).end : null;
	for(const [day, [override]] of [...groups.byOccurrence].sort(([a], [b]) => a - b)) {
		const recurrenceId = getEventTimes(timeblock, day).start;
		if(override.overrideDeletion) {
			exDates.push(recurrenceId);
			continue;
		}
		const times = getEventTimes(override, 0);
		if(override.projectId !== timeblock.projectId) {
			exDates.push(recurrenceId);
			const event = createEvent(override, override.syncIdHash, times, projects.get(override.projectId)!);
			otherResources.push(createResource(timeblock, override, [event], times.start, times.end));
			continue;
		}
		exceptions.push(createEvent(override, timeblock.syncIdHash, times, project, event => addDateProperty(event, "recurrence-id", recurrenceId)));
		rangeStart = DateTime.min(rangeStart, times.start);
		rangeEnd = rangeEnd && DateTime.max(rangeEnd, times.end);
	}

	const mainEvent = createEvent(timeblock, timeblock.syncIdHash, firstTimes, project, event => {
		event.addPropertyWithValue("rrule", ICAL.Recur.fromData({
			freq: recurrence === RECURRENCE_DAILY ? "DAILY" : "WEEKLY",
			// UNTIL has to be floating as well, as DTSTART is floating (RFC 5545 section 3.3.10)
			until: lastDay != null ? toFloatingTime(getEventTimes(timeblock, lastDay).start) : undefined,
		}));
		exDates.forEach(date => addDateProperty(event, "exdate", date));
	});
	return [createResource(timeblock, timeblock, [mainEvent, ...exceptions], rangeStart, rangeEnd), ...otherResources];
}

/**
 * Creates the resource of [entry], which is [timeblock] or one of its overrides
 */
function createResource(
	timeblock: TimeblockPayload,
	entry: TimeblockPayload,
	events: ICAL.Component[],
	rangeStart: DateTime,
	rangeEnd: DateTime | null,
): CalendarResource {
	return {
		calendarId: entry.projectId,
		syncIdHash: entry.syncIdHash,
		groupSyncIdHash: timeblock.syncIdHash,
		ics: createCalendar(events).toString() + "\r\n",
		rangeStart: rangeStart.toMillis(),
		rangeEnd: rangeEnd?.toMillis() ?? null,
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
