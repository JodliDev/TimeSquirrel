import ICAL from "ical.js";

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
