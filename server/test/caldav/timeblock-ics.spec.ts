import { describe, expect, it } from "vitest";
import { generateTimeblockIcs, isMergedOverride, parseTimeblockIcs, TimeblockPayload } from "../../src/caldav/timeblock-ics";
import { CalDavError } from "../../src/caldav/ics";

function timeblock(values: Partial<TimeblockPayload>): TimeblockPayload {
	return {
		syncIdHash: "main",
		lastChange: Date.UTC(2026, 10, 1),
		description: "Work",
		date: "2026-11-09",
		startTime: "09:00",
		endTime: "11:30",
		recurrence: "none",
		endRecurrence: null,
		projectId: "project1",
		overrideFor: null,
		exceptionDates: [],
		...values,
	};
}

function lines(ics: string): string[] {
	return ics.split("\r\n");
}

describe("generateTimeblockIcs", () => {
	it("generates a single event with floating times", () => {
		const ics = generateTimeblockIcs(timeblock({}));
		const icsLines = lines(ics);

		expect(icsLines[0]).toBe("BEGIN:VCALENDAR");
		expect(icsLines).toContain("UID:main");
		expect(icsLines).toContain("DTSTART:20261109T090000");
		expect(icsLines).toContain("DTEND:20261109T113000");
		expect(icsLines).toContain("SUMMARY:Work");
		expect(icsLines).toContain("DTSTAMP:20261101T000000Z");
		expect(ics).not.toContain("RRULE");
		expect(ics.endsWith("END:VCALENDAR\r\n")).toBe(true);
	});

	it("ends on the next day if the end time is not after the start time", () => {
		const icsLines = lines(generateTimeblockIcs(timeblock({ startTime: "22:00", endTime: "01:00" })));
		expect(icsLines).toContain("DTEND:20261110T010000");
	});

	it("omits the summary if there is no description", () => {
		expect(generateTimeblockIcs(timeblock({ description: "" }))).not.toContain("SUMMARY");
	});

	it("adds a floating RRULE for recurring timeblocks", () => {
		expect(lines(generateTimeblockIcs(timeblock({ recurrence: "DAILY" })))).toContain("RRULE:FREQ=DAILY");
		expect(lines(generateTimeblockIcs(timeblock({ recurrence: "WEEKLY", endRecurrence: "2026-12-31" }))))
			.toContain("RRULE:FREQ=WEEKLY;UNTIL=20261231T235959");
		expect(lines(generateTimeblockIcs(timeblock({ recurrence: "MONTHLY" })))).toContain("RRULE:FREQ=MONTHLY");
	});

	it("adds BYDAY for weekly timeblocks with weekdays only", () => {
		const rrule = (values: Partial<TimeblockPayload>) => lines(generateTimeblockIcs(timeblock(values))).find(line => line.startsWith("RRULE"));
		expect(rrule({ recurrence: "WEEKLY", weekdays: "MO,WE,FR" })).toBe("RRULE:FREQ=WEEKLY;BYDAY=MO,WE,FR");
		expect(rrule({ recurrence: "WEEKLY", weekdays: "FR,invalid,MO" })).toBe("RRULE:FREQ=WEEKLY;BYDAY=MO,FR");
		expect(rrule({ recurrence: "WEEKLY", weekdays: null })).toBe("RRULE:FREQ=WEEKLY");
		expect(rrule({ recurrence: "DAILY", weekdays: "MO,WE" })).toBe("RRULE:FREQ=DAILY");
	});

	it("merges overrides of the same project and excludes exceptionDates", () => {
		const main = timeblock({ recurrence: "WEEKLY", exceptionDates: ["2026-11-16", "2026-11-23", "2026-11-30"] });
		const sameProject = timeblock({ syncIdHash: "override1", overrideFor: "main", date: "2026-11-23", startTime: "13:00", endTime: "14:00", description: "Moved" });
		const otherProject = timeblock({ syncIdHash: "override2", overrideFor: "main", date: "2026-11-30", projectId: "project2" });

		const ics = generateTimeblockIcs(main, [sameProject, otherProject]);
		const icsLines = lines(ics);

		expect(icsLines).toContain("EXDATE:20261116T090000");
		expect(icsLines).toContain("EXDATE:20261130T090000");
		// The day of a merged override is not excluded, it is replaced via RECURRENCE-ID
		expect(icsLines).not.toContain("EXDATE:20261123T090000");

		expect(ics.match(/BEGIN:VEVENT/g)).toHaveLength(2);
		expect(icsLines.filter(line => line === "UID:main")).toHaveLength(2);
		expect(icsLines).toContain("RECURRENCE-ID:20261123T090000");
		expect(icsLines).toContain("DTSTART:20261123T130000");
		expect(icsLines).toContain("SUMMARY:Moved");
		expect(ics).not.toContain("override2");
	});
});

describe("isMergedOverride", () => {
	it("only merges overrides of recurring timeblocks with the same project", () => {
		const override = timeblock({ syncIdHash: "override", overrideFor: "main" });
		expect(isMergedOverride(timeblock({ recurrence: "DAILY" }), override)).toBe(true);
		expect(isMergedOverride(timeblock({ recurrence: "DAILY", projectId: "other" }), override)).toBe(false);
		expect(isMergedOverride(timeblock({ recurrence: "none" }), override)).toBe(false);
	});
});

function vcalendar(...lines: string[]): string {
	return ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Test//EN", ...lines, "END:VCALENDAR", ""].join("\r\n");
}

function vevent(...lines: string[]): string[] {
	return ["BEGIN:VEVENT", "UID:event", "DTSTAMP:20261101T000000Z", ...lines, "END:VEVENT"];
}

const VIENNA = [
	"BEGIN:VTIMEZONE",
	"TZID:Europe/Vienna",
	"BEGIN:STANDARD",
	"DTSTART:19701025T030000",
	"RRULE:FREQ=YEARLY;BYMONTH=10;BYDAY=-1SU",
	"TZOFFSETFROM:+0200",
	"TZOFFSETTO:+0100",
	"END:STANDARD",
	"BEGIN:DAYLIGHT",
	"DTSTART:19700329T020000",
	"RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=-1SU",
	"TZOFFSETFROM:+0100",
	"TZOFFSETTO:+0200",
	"END:DAYLIGHT",
	"END:VTIMEZONE",
];

function expectCalDavError(ics: string, status: number): void {
	try {
		parseTimeblockIcs(ics);
	} catch(error) {
		expect(error).toBeInstanceOf(CalDavError);
		expect((error as CalDavError).status).toBe(status);
		return;
	}
	throw new Error("Expected a CalDavError");
}

describe("parseTimeblockIcs", () => {
	it("reads the values generated by generateTimeblockIcs", () => {
		const main = timeblock({ recurrence: "WEEKLY", endRecurrence: "2026-12-28", exceptionDates: ["2026-11-16", "2026-11-30"] });
		const override = timeblock({ syncIdHash: "override", overrideFor: "main", date: "2026-11-23", startTime: "13:00", endTime: "14:00", description: "Moved" });

		const parsed = parseTimeblockIcs(generateTimeblockIcs(main, [override]));

		expect(parsed.main).toEqual({
			description: "Work",
			date: "2026-11-09",
			startTime: "09:00",
			endTime: "11:30",
			recurrence: "WEEKLY",
			weekdays: null,
			endRecurrence: "2026-12-28",
			exceptionDates: ["2026-11-16", "2026-11-30"],
		});
		expect(parsed.overrides).toEqual([{
			recurrenceDate: "2026-11-23",
			timeblock: { description: "Moved", date: "2026-11-23", startTime: "13:00", endTime: "14:00", recurrence: "none", weekdays: null, endRecurrence: null, exceptionDates: [] },
		}]);
	});

	it("uses the wall clock time of the event timezone", () => {
		const parsed = parseTimeblockIcs(vcalendar(
			...VIENNA,
			...vevent(
				"DTSTART;TZID=Europe/Vienna:20261109T090000",
				"DURATION:PT90M",
				"RRULE:FREQ=WEEKLY;BYDAY=MO;UNTIL=20261130T225959Z",
				// UTC times are converted into the timezone of the event
				"EXDATE:20261116T080000Z",
			),
		));
		expect(parsed.main).toMatchObject({
			startTime: "09:00",
			endTime: "10:30",
			recurrence: "WEEKLY",
			endRecurrence: "2026-11-30",
			exceptionDates: ["2026-11-16"],
		});
	});

	it("converts COUNT into endRecurrence", () => {
		const parsed = parseTimeblockIcs(vcalendar(...vevent("DTSTART:20261109T090000", "DTEND:20261109T100000", "RRULE:FREQ=DAILY;COUNT=3")));
		expect(parsed.main).toMatchObject({ recurrence: "DAILY", endRecurrence: "2026-11-11" });
	});

	it("parses weekdays", () => {
		const parse = (rrule: string) => parseTimeblockIcs(vcalendar(...vevent("DTSTART:20261109T090000", "DTEND:20261109T100000", `RRULE:${rrule}`))).main;

		// 2026-11-09 is a Monday
		expect(parse("FREQ=WEEKLY;BYDAY=FR,MO,WE")).toMatchObject({ date: "2026-11-09", recurrence: "WEEKLY", weekdays: "MO,WE,FR", endRecurrence: null });
		expect(parse("FREQ=WEEKLY;BYDAY=MO,WE;COUNT=3")).toMatchObject({ weekdays: "MO,WE", endRecurrence: "2026-11-16" });
		expect(parse("FREQ=DAILY;BYDAY=MO,TU,WE,TH,FR")).toMatchObject({ recurrence: "WEEKLY", weekdays: "MO,TU,WE,TH,FR" });
		// Has to be null (not missing), so it replaces the weekdays of an existing timeblock
		expect(parse("FREQ=WEEKLY;BYDAY=MO").weekdays).toBeNull();
		expect(parse("FREQ=DAILY").weekdays).toBeNull();
		// The first day is moved to the first occurrence
		expect(parse("FREQ=WEEKLY;BYDAY=TU,TH")).toMatchObject({ date: "2026-11-10", weekdays: "TU,TH" });
		expect(parse("FREQ=WEEKLY;BYDAY=SU")).toMatchObject({ date: "2026-11-15", weekdays: null });
	});

	it("keeps weekdays when reading a generated event", () => {
		const main = timeblock({ recurrence: "WEEKLY", weekdays: "MO,WE,FR", endRecurrence: "2026-11-20", exceptionDates: ["2026-11-11"] });
		expect(parseTimeblockIcs(generateTimeblockIcs(main)).main)
			.toMatchObject({ date: "2026-11-09", recurrence: "WEEKLY", weekdays: "MO,WE,FR", endRecurrence: "2026-11-20", exceptionDates: ["2026-11-11"] });
	});

	it("parses monthly recurrences", () => {
		const parsed = parseTimeblockIcs(vcalendar(...vevent("DTSTART:20261109T090000", "DTEND:20261109T100000", "RRULE:FREQ=MONTHLY;COUNT=3")));
		expect(parsed.main).toMatchObject({ recurrence: "MONTHLY", endRecurrence: "2027-01-09" });
		const byMonthDay = parseTimeblockIcs(vcalendar(...vevent("DTSTART:20261109T090000", "DTEND:20261109T100000", "RRULE:FREQ=MONTHLY;BYMONTHDAY=9")));
		expect(byMonthDay.main).toMatchObject({ recurrence: "MONTHLY", endRecurrence: null });
	});

	it("excludes cancelled occurrences", () => {
		const parsed = parseTimeblockIcs(vcalendar(
			...vevent("DTSTART:20261109T090000", "DTEND:20261109T100000", "RRULE:FREQ=DAILY"),
			...vevent("RECURRENCE-ID:20261110T090000", "DTSTART:20261110T090000", "DTEND:20261110T100000", "STATUS:CANCELLED"),
		));
		expect(parsed.main.exceptionDates).toEqual(["2026-11-10"]);
		expect(parsed.overrides).toEqual([]);
	});

	it("rejects invalid and unsupported events", () => {
		expectCalDavError("not an ics", 400);
		expectCalDavError(vcalendar(...vevent("DTEND:20261109T100000")), 400);
		expectCalDavError(vcalendar(...vevent("DTSTART:20261109T090000", "DTEND:20261111T090000")), 403);
		expectCalDavError(vcalendar(...vevent("DTSTART:20261109T090000", "DTEND:20261109T090000")), 403);
		expectCalDavError(vcalendar(...vevent("DTSTART:20261109T090000", "DTEND:20261109T100000", "RRULE:FREQ=YEARLY")), 403);
		expectCalDavError(vcalendar(...vevent("DTSTART:20261109T090000", "DTEND:20261109T100000", "RRULE:FREQ=MONTHLY;BYMONTHDAY=10")), 403);
		expectCalDavError(vcalendar(...vevent("DTSTART:20261109T090000", "DTEND:20261109T100000", "RRULE:FREQ=MONTHLY;BYDAY=2MO")), 403);
		expectCalDavError(vcalendar(...vevent("DTSTART:20261109T090000", "DTEND:20261109T100000", "RRULE:FREQ=DAILY;INTERVAL=2")), 403);
		expectCalDavError(vcalendar(...vevent("DTSTART:20261109T090000", "DTEND:20261109T100000", "RRULE:FREQ=WEEKLY;BYDAY=1MO")), 403);
		expectCalDavError(vcalendar(...vevent("DTSTART:20261109T090000", "DTEND:20261109T100000", "RRULE:FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,TU")), 403);
		expectCalDavError(vcalendar("BEGIN:VTODO", "UID:todo", "END:VTODO"), 403);
	});
});
