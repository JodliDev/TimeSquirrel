import ICAL from "ical.js";

/** iCalendar weekdays, indexed like Date.getUTCDay() */
const ICAL_WEEKDAYS = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"];

/** Error with the HTTP status that should be sent to the CalDav client */
export class CalDavError extends Error {
	readonly status: number;

	constructor(status: number, message: string) {
		super(message);
		this.status = status;
	}
}

export function unsupported(message: string): CalDavError {
	return new CalDavError(403, message);
}

export function createVCalendar(): ICAL.Component {
	const vcalendar = new ICAL.Component("vcalendar");
	vcalendar.addPropertyWithValue("version", "2.0");
	vcalendar.addPropertyWithValue("prodid", "-//TimeSquirrel//CalDav//EN");
	return vcalendar;
}

export function vCalendarToString(vcalendar: ICAL.Component): string {
	return `${vcalendar.toString()}\r\n`;
}

/**
 * Parses [ics] into its VCALENDAR component.
 * Throws a {@link CalDavError} if the ics is invalid.
 */
export function parseVCalendar(ics: string): ICAL.Component {
	let vcalendar: ICAL.Component;
	try {
		vcalendar = new ICAL.Component(ICAL.parse(ics));
	} catch {
		throw new CalDavError(400, "Invalid iCalendar data");
	}
	if(vcalendar.name !== "vcalendar") {
		throw new CalDavError(400, "VCALENDAR is missing");
	}
	return vcalendar;
}

/**
 * Throws a {@link CalDavError} if [vcalendar] contains components other than [componentName] (and VTIMEZONE)
 * @returns The components named [componentName]
 */
export function getOnlyComponents(vcalendar: ICAL.Component, componentName: string): ICAL.Component[] {
	const components = vcalendar.getAllSubcomponents();
	if(components.some(component => component.name !== componentName && component.name !== "vtimezone")) {
		throw unsupported(`Only one type of component (${componentName.toUpperCase()}) is supported per object`);
	}
	return components.filter(component => component.name === componentName);
}


export function twoDigits(value: number): string {
	return value.toString().padStart(2, "0");
}

export function formatDate(time: ICAL.Time): string {
	return `${time.year.toString().padStart(4, "0")}-${twoDigits(time.month)}-${twoDigits(time.day)}`;
}

export function formatTime(time: ICAL.Time): string {
	return `${twoDigits(time.hour)}:${twoDigits(time.minute)}`;
}

export function toMinutes(time: ICAL.Time): number {
	return Date.UTC(time.year, time.month - 1, time.day, time.hour, time.minute) / 60000;
}

export function weekday(time: ICAL.Time): string {
	return ICAL_WEEKDAYS[new Date(Date.UTC(time.year, time.month - 1, time.day)).getUTCDay()];
}

/** The timezone of [time] if it is a real timezone (defined by a VTIMEZONE of the ics) */
export function definedZone(time: ICAL.Time): ICAL.Timezone | null {
	const zone = time.zone;
	return zone instanceof ICAL.Timezone && zone !== ICAL.Timezone.utcTimezone && zone !== ICAL.Timezone.localTimezone
		? zone
		: null;
}

/**
 * We use wall clock times without timezone. Times with a TZID (or floating times) are used as they are.
 * UTC times are converted into [zone] (the timezone of the event), or into the timezone of the server if there is none.
 */
export function wallClock(time: ICAL.Time, zone: ICAL.Timezone | null): ICAL.Time {
	if(time.zone !== ICAL.Timezone.utcTimezone || time.isDate) {
		return time;
	}
	return zone ? time.convertToZone(zone) : ICAL.Time.fromJSDate(time.toJSDate(), false);
}

/** Creates a floating (no timezone) time from a `YYYY-MM-DD` date and a `HH:mm` time */
export function floatingTime(date: string, time: string): ICAL.Time {
	return ICAL.Time.fromDateTimeString(`${date}T${time}:00`);
}