import ICAL from "ical.js";
import { DateTime } from "luxon";
import { CalendarProject } from "./project";
import { daysBetween, EventTimes, getEventTimes, groupOverrides, RECURRENCE_DAILY, TimeblockPayload } from "./timeblock";

/**
 * Bump whenever the generated iCalendar output changes, so existing CalDavEntry rows get regenerated
 */
export const RENDER_VERSION = 4;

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
	for(const [day, [override]] of [...groups.byOccurrence].sort(([a], [b]) => a - b)) {
		const recurrenceId = getEventTimes(timeblock, day).start;
		if(override.overrideDeletion) {
			exDates.push(recurrenceId);
			continue;
		}
		const times = getEventTimes(override, 0);
		exceptions.push(createEvent(override, timeblock.syncIdHash, times, projects, event => addDateProperty(event, "recurrence-id", recurrenceId)));
		usedEntries.push(override);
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
