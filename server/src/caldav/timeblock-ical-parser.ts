import ICAL from "ical.js";
import { DateTime, IANAZone } from "luxon";
import { CALENDAR_ZONE, RECURRENCE_DAILY, RECURRENCE_WEEKLY } from "./timeblock-ical";

/**
 * Error with an HTTP status that is sent to the CalDAV client
 */
export class CalDavError extends Error {
	readonly expose = true;
	readonly status: number;

	constructor(status: number, message: string) {
		super(message);
		this.status = status;
	}
}

function unsupported(message: string): never {
	throw new CalDavError(403, message);
}

function invalid(message: string): never {
	throw new CalDavError(400, message);
}

/**
 * A VEVENT that was sent by a CalDAV client. Times are wall clock times in {@link CALENDAR_ZONE}
 */
export interface ParsedEvent {
	summary: string;
	categories: string[];
	start: DateTime;
	end: DateTime;
}

export interface ParsedRecurrence {
	frequency: typeof RECURRENCE_DAILY | typeof RECURRENCE_WEEKLY;
	// Last day (local midnight) with an occurrence, null if it recurs indefinitely
	endRecurrence: DateTime | null;
	// Start times of excluded occurrences
	exDates: DateTime[];
}

export interface ParsedException {
	// Original start time of the replaced occurrence
	recurrenceId: DateTime;
	// Null if the occurrence is cancelled
	event: ParsedEvent | null;
}

/**
 * Content of a calendar object resource that was sent by a CalDAV client
 */
export interface ParsedResource {
	master: ParsedEvent;
	recurrence: ParsedRecurrence | null;
	exceptions: ParsedException[];
}

const WEEKDAYS = ["MO", "TU", "WE", "TH", "FR", "SA", "SU"];

/**
 * Parses a calendar object resource (one VEVENT with optional exceptions) into the parts that can be stored as timeblocks.
 * Throws a {@link CalDavError} for data that can not be represented by timeblocks.
 * Times are returned as wall clock times in {@link CALENDAR_ZONE} (see {@link TimeConverter}).
 */
export function parseCalendarResource(ics: string): ParsedResource {
	let calendar: ICAL.Component;
	try {
		calendar = new ICAL.Component(ICAL.parse(ics));
	}
	catch(error) {
		invalid(`Invalid iCalendar data: ${(error as Error).message}`);
	}
	if(calendar.name !== "vcalendar") {
		invalid("Expected a VCALENDAR");
	}
	if(calendar.getAllSubcomponents().some(component => component.name !== "vevent" && component.name !== "vtimezone")) {
		unsupported("Only events are supported");
	}

	const timezones = new Map<string, ICAL.Timezone>();
	for(const component of calendar.getAllSubcomponents("vtimezone")) {
		const tzid = String(component.getFirstPropertyValue("tzid"));
		timezones.set(tzid, new ICAL.Timezone({ component, tzid }));
	}

	const events = calendar.getAllSubcomponents("vevent");
	const uids = new Set(events.map(event => String(event.getFirstPropertyValue("uid"))));
	if(uids.size !== 1) {
		invalid("A calendar object resource has to contain events with exactly one UID");
	}
	const masters = events.filter(event => !event.hasProperty("recurrence-id"));
	if(masters.length !== 1) {
		unsupported(masters.length ? "Only one event without RECURRENCE-ID is allowed" : "Exceptions without their recurring event are not supported");
	}
	const masterComponent = masters[0];
	const converter = new TimeConverter(timezones, firstValue(masterComponent.getFirstProperty("dtstart")?.getParameter("tzid")));
	const master = parseEvent(masterComponent, converter);
	const recurrence = parseRecurrence(masterComponent, master, converter);

	const exceptions: ParsedException[] = [];
	for(const component of events.filter(event => event !== masterComponent)) {
		if(!recurrence) {
			unsupported("Exceptions are only supported for recurring events");
		}
		const recurrenceIdProperty = component.getFirstProperty("recurrence-id")!;
		if(String(recurrenceIdProperty.getParameter("range") ?? "").toUpperCase() === "THISANDFUTURE") {
			unsupported("RANGE=THISANDFUTURE is not supported");
		}
		const isCancelled = String(component.getFirstPropertyValue("status") ?? "").toUpperCase() === "CANCELLED";
		exceptions.push({
			recurrenceId: converter.fromProperty(recurrenceIdProperty),
			event: isCancelled ? null : parseEvent(component, converter),
		});
	}
	return { master, recurrence, exceptions };
}

function parseEvent(component: ICAL.Component, converter: TimeConverter): ParsedEvent {
	const startProperty = component.getFirstProperty("dtstart");
	if(!startProperty) {
		invalid("DTSTART is missing");
	}
	const start = converter.fromProperty(startProperty);
	const endProperty = component.getFirstProperty("dtend");
	const duration = component.getFirstPropertyValue("duration") as ICAL.Duration | null;
	let end: DateTime;
	if(endProperty) {
		end = converter.fromProperty(endProperty);
	}
	else if(duration) {
		end = start.plus({ seconds: duration.toSeconds() });
	}
	else {
		end = start;
	}

	return {
		summary: String(component.getFirstPropertyValue("summary") ?? "").trim(),
		categories: component.getAllProperties("categories")
			.flatMap(property => property.getValues())
			.map(category => String(category).trim())
			.filter(category => !!category),
		start,
		end,
	};
}

function parseRecurrence(component: ICAL.Component, master: ParsedEvent, converter: TimeConverter): ParsedRecurrence | null {
	const rules = component.getAllProperties("rrule");
	if(component.hasProperty("rdate") || component.hasProperty("exrule") || rules.length > 1) {
		unsupported("Only a single RRULE is supported");
	}
	if(!rules.length) {
		return null;
	}

	const rule = rules[0].getFirstValue() as ICAL.Recur;
	const frequency = rule.freq === "DAILY" ? RECURRENCE_DAILY : rule.freq === "WEEKLY" ? RECURRENCE_WEEKLY : null;
	if(!frequency) {
		unsupported("Only daily and weekly recurrences are supported");
	}
	if((rule.interval ?? 1) !== 1) {
		unsupported("Recurrence intervals are not supported");
	}
	for(const [part, values] of Object.entries(rule.parts)) {
		const isStartWeekday = part === "BYDAY" && frequency === RECURRENCE_WEEKLY
			&& values.length === 1 && values[0] === WEEKDAYS[master.start.weekday - 1];
		if(!isStartWeekday) {
			unsupported("Weekly recurrences are only supported on the weekday of the event");
		}
	}

	const startDay = master.start.startOf("day");
	const step = frequency === RECURRENCE_DAILY ? 1 : 7;
	let endRecurrence: DateTime | null = null;
	if(rule.count) {
		endRecurrence = startDay.plus({ days: (rule.count - 1) * step });
	}
	else if(rule.until) {
		// UNTIL is inclusive. If it is earlier than the occurrence on its day, that occurrence is excluded
		const until = rule.until.isDate
			? converter.fromDate(rule.until)
			: converter.fromTime(rule.until);
		const untilDay = until.startOf("day");
		const occurrence = master.start.plus({ days: calendarDaysBetween(startDay, untilDay) });
		endRecurrence = !rule.until.isDate && occurrence > until ? untilDay.minus({ days: 1 }) : untilDay;
	}

	const exDates = component.getAllProperties("exdate").flatMap(property => {
		const tzid = property.getParameter("tzid");
		return property.getValues().map(value => {
			const time = value as ICAL.Time;
			return time.isDate ? converter.fromDate(time) : converter.fromTime(time, tzid);
		});
	});
	return { frequency, endRecurrence, exDates };
}

/**
 * Returns the number of calendar days between [from] and [to]
 */
export function calendarDaysBetween(from: DateTime, to: DateTime): number {
	return Math.round(to.startOf("day").diff(from.startOf("day"), "days").days);
}

function firstValue(value: string | string[] | null | undefined): string | undefined {
	return (Array.isArray(value) ? value[0] : value) ?? undefined;
}

/**
 * Converts iCalendar times into the wall clock times they show in the time zone of the event (the TZID of its DTSTART),
 * returned as DateTimes in {@link CALENDAR_ZONE}.
 * Times in other zones (e.g. UNTIL, which has to be in UTC) are converted into the time zone of the event first.
 * Events without a time zone (floating or UTC) keep their wall clock times.
 */
class TimeConverter {
	// VTIMEZONE components of the calendar object resource, keyed by TZID
	private readonly timezones: Map<string, ICAL.Timezone>;
	private readonly eventTzid?: string;

	constructor(timezones: Map<string, ICAL.Timezone>, eventTzid?: string) {
		this.timezones = timezones;
		this.eventTzid = eventTzid;
	}

	fromProperty(property: ICAL.Property): DateTime {
		const time = property.getFirstValue() as ICAL.Time;
		if(time.isDate) {
			unsupported("All-day events are not supported");
		}
		return this.fromTime(time, property.getParameter("tzid"));
	}

	fromTime(time: ICAL.Time, tzid?: string | string[] | null): DateTime {
		const timeTzid = time.zone === ICAL.Timezone.utcTimezone ? "UTC" : firstValue(tzid);
		if(timeTzid && this.eventTzid && timeTzid !== this.eventTzid) {
			const millis = this.toMillis(time, timeTzid);
			const converted = millis != null ? this.toEventZone(millis) : null;
			if(converted) {
				return converted;
			}
		}
		return toWallClock(time);
	}

	fromDate(time: ICAL.Time): DateTime {
		return DateTime.fromObject({ year: time.year, month: time.month, day: time.day }, { zone: CALENDAR_ZONE });
	}

	private toMillis(time: ICAL.Time, tzid: string): number | null {
		// Prefer IANA rules over the VTIMEZONE, they are usually more accurate
		if(IANAZone.isValidZone(tzid)) {
			return toWallClock(time).setZone(tzid, { keepLocalTime: true }).toMillis();
		}
		const timezone = this.timezones.get(tzid);
		if(!timezone) {
			return null;
		}
		const zoned = time.clone();
		zoned.zone = timezone;
		return zoned.toUnixTime() * 1000;
	}

	private toEventZone(millis: number): DateTime | null {
		const tzid = this.eventTzid!;
		if(IANAZone.isValidZone(tzid)) {
			return DateTime.fromMillis(millis, { zone: tzid }).setZone(CALENDAR_ZONE, { keepLocalTime: true });
		}
		const timezone = this.timezones.get(tzid);
		return timezone ? toWallClock(ICAL.Time.fromJSDate(new Date(millis), true).convertToZone(timezone)) : null;
	}
}

function toWallClock(time: ICAL.Time): DateTime {
	return DateTime.fromObject(
		{ year: time.year, month: time.month, day: time.day, hour: time.hour, minute: time.minute, second: time.second },
		{ zone: CALENDAR_ZONE },
	);
}
