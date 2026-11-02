import { describe, it, expect } from "vitest";
import { CalDavError } from "./caldav-error";
import { parseCalendarResource } from "./timeblock-ical-parser";

function vcalendar(events: string[][], extra: string[] = []): string {
	return ["BEGIN:VCALENDAR", "VERSION:2.0", ...extra, ...events.flatMap(event => ["BEGIN:VEVENT", "UID:test", ...event, "END:VEVENT"]), "END:VCALENDAR", ""].join("\r\n");
}

function expectError(ics: string, status: number, message: string): void {
	let error: unknown;
	try {
		parseCalendarResource(ics);
	}
	catch(e) {
		error = e;
	}
	expect(error).toBeInstanceOf(CalDavError);
	expect((error as CalDavError).status).toBe(status);
	expect((error as CalDavError).message).toContain(message);
}

const WINDOWS_TIMEZONE = [
	"BEGIN:VTIMEZONE",
	"TZID:W. Europe Standard Time",
	"BEGIN:STANDARD",
	"DTSTART:16010101T030000",
	"TZOFFSETFROM:+0200",
	"TZOFFSETTO:+0100",
	"RRULE:FREQ=YEARLY;BYDAY=-1SU;BYMONTH=10",
	"END:STANDARD",
	"BEGIN:DAYLIGHT",
	"DTSTART:16010101T020000",
	"TZOFFSETFROM:+0100",
	"TZOFFSETTO:+0200",
	"RRULE:FREQ=YEARLY;BYDAY=-1SU;BYMONTH=3",
	"END:DAYLIGHT",
	"END:VTIMEZONE",
];

describe("parseCalendarResource", () => {
	it("should keep the wall clock times of the time zone of the event", () => {
		const result = parseCalendarResource(vcalendar([[
			"DTSTART;TZID=W. Europe Standard Time:20260715T090000",
			"DTEND:20260715T080000Z",
			"SUMMARY: Work - Meeting ",
			"CATEGORIES:Work,Other",
		]], WINDOWS_TIMEZONE));
		expect(result.master.start.toISO()).toBe("2026-07-15T09:00:00.000Z");
		// Times in other zones are converted into the time zone of the event (UTC+2 in July)
		expect(result.master.end.toISO()).toBe("2026-07-15T10:00:00.000Z");
		expect(result.master.summary).toBe("Work - Meeting");
		expect(result.master.categories).toEqual(["Work", "Other"]);
		expect(result.recurrence).toBeNull();
	});

	it("should keep floating times and UTC times of events without a time zone and support DURATION", () => {
		const result = parseCalendarResource(vcalendar([["DTSTART:20260115T090000", "DURATION:PT1H30M"]]));
		expect(result.master.start.toISO()).toBe("2026-01-15T09:00:00.000Z");
		expect(result.master.end.toISO()).toBe("2026-01-15T10:30:00.000Z");
		const utc = parseCalendarResource(vcalendar([["DTSTART:20260115T080000Z", "DTEND:20260115T090000Z"]]));
		expect(utc.master.start.toISO()).toBe("2026-01-15T08:00:00.000Z");
	});

	it("should convert COUNT and UNTIL into the last day", () => {
		const parse = (rule: string) => parseCalendarResource(vcalendar([[
			"DTSTART;TZID=Europe/Vienna:20260115T090000",
			"DTEND;TZID=Europe/Vienna:20260115T100000",
			rule,
		]])).recurrence!;
		expect(parse("RRULE:FREQ=WEEKLY;COUNT=3").endRecurrence!.toISODate()).toBe("2026-01-29");
		expect(parse("RRULE:FREQ=DAILY").endRecurrence).toBeNull();
		// UNTIL is inclusive
		expect(parse("RRULE:FREQ=DAILY;UNTIL=20260120T080000Z").endRecurrence!.toISODate()).toBe("2026-01-20");
		expect(parse("RRULE:FREQ=DAILY;UNTIL=20260120T075959Z").endRecurrence!.toISODate()).toBe("2026-01-19");
		expect(parse("RRULE:FREQ=DAILY;UNTIL=20260120").endRecurrence!.toISODate()).toBe("2026-01-20");
		// BYDAY is allowed when it is the weekday of DTSTART (a Thursday)
		expect(parse("RRULE:FREQ=WEEKLY;BYDAY=TH;WKST=MO").frequency).toBe("weekly");
	});

	it("should parse exceptions", () => {
		const result = parseCalendarResource(vcalendar([
			[
				"DTSTART;TZID=Europe/Vienna:20260115T090000",
				"DTEND;TZID=Europe/Vienna:20260115T100000",
				"RRULE:FREQ=DAILY",
				"EXDATE:20260116T080000Z,20260117T080000Z",
				"EXDATE;VALUE=DATE:20260118",
			],
			[
				"RECURRENCE-ID;TZID=Europe/Vienna:20260119T090000",
				"DTSTART;TZID=Europe/Vienna:20260119T110000",
				"DTEND;TZID=Europe/Vienna:20260119T120000",
			],
			["RECURRENCE-ID:20260120T080000Z", "DTSTART:20260120T080000Z", "STATUS:CANCELLED"],
		]));
		expect(result.recurrence!.exDates.map(date => date.toISODate())).toEqual(["2026-01-16", "2026-01-17", "2026-01-18"]);
		expect(result.exceptions).toHaveLength(2);
		expect(result.exceptions[0].recurrenceId.toISO()).toBe("2026-01-19T09:00:00.000Z");
		expect(result.exceptions[0].event!.start.toISO()).toBe("2026-01-19T11:00:00.000Z");
		expect(result.exceptions[1].event).toBeNull();
	});

	it("should reject data that can not be stored as timeblocks", () => {
		const times = ["DTSTART:20260115T080000Z", "DTEND:20260115T090000Z"];
		expectError("garbage", 400, "Invalid iCalendar data");
		expectError(vcalendar([["DTSTART;VALUE=DATE:20260115"]]), 403, "All-day events");
		expectError(vcalendar([[...times, "RRULE:FREQ=WEEKLY;BYDAY=MO,TH"]]), 403, "weekday of the event");
		expectError(vcalendar([[...times, "RRULE:FREQ=DAILY;INTERVAL=2"]]), 403, "intervals");
		expectError(vcalendar([[...times, "RDATE:20260120T080000Z"]]), 403, "single RRULE");
		expectError(vcalendar([[...times], ["RECURRENCE-ID:20260116T080000Z", ...times]]), 403, "only supported for recurring events");
		expectError(vcalendar([["RECURRENCE-ID:20260116T080000Z", ...times]]), 403, "without their recurring event");
		expectError(vcalendar([[...times, "RRULE:FREQ=DAILY"], ["RECURRENCE-ID:20260116T080000Z", "DTSTART:20260117T080000Z", "DTEND:20260117T090000Z"]]), 403, "within their day");
		expectError(["BEGIN:VCALENDAR", "BEGIN:VTODO", "UID:x", "END:VTODO", "END:VCALENDAR", ""].join("\r\n"), 403, "Only events");
	});
});
