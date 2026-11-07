import { describe, it, expect } from "vitest";
import { buildResourceEvents, buildTimeblockEvent, getResourceDays, overlapsRange } from "./timeblock-ical";
import { TimeblockPayload } from "./timeblock";

function timeblock(values: Partial<TimeblockPayload>): TimeblockPayload {
	return {
		syncIdHash: "tb1",
		lastChange: Date.UTC(2026, 9, 1, 12),
		description: "",
		date: "2026-10-19",
		startTime: "09:00",
		endTime: "10:30",
		recurrence: "none",
		projectId: "project1",
		...values,
	};
}

function lines(ics: string): string[] {
	return ics.split("\r\n").filter(line => line);
}

describe("buildTimeblockEvent", () => {
	it("builds a single event with floating times", () => {
		const ics = buildTimeblockEvent(timeblock({ description: "Meeting" }));
		expect(lines(ics)).toEqual([
			"BEGIN:VEVENT",
			"UID:tb1",
			"DTSTAMP:20261001T120000Z",
			"LAST-MODIFIED:20261001T120000Z",
			"DTSTART:20261019T090000",
			"DTEND:20261019T103000",
			"SUMMARY:Meeting",
			"END:VEVENT",
		]);
	});

	it("builds a recurring event with RRULE and EXDATEs for its exceptionDates", () => {
		const ics = buildTimeblockEvent(timeblock({
			recurrence: "weekly",
			endRecurrence: "2026-12-28",
			exceptionDates: ["2026-10-26", "2026-11-09"],
		}));
		const result = lines(ics);
		expect(result).toContain("RRULE:FREQ=WEEKLY;UNTIL=20261228T090000");
		expect(result).toContain("EXDATE:20261026T090000");
		expect(result).toContain("EXDATE:20261109T090000");
		// Without description, the project name is added when loading
		expect(ics).not.toContain("SUMMARY");
	});

	it("builds daily events without end of recurrence", () => {
		expect(lines(buildTimeblockEvent(timeblock({ recurrence: "daily" })))).toContain("RRULE:FREQ=DAILY");
	});

	it("omits DTEND if the end is not after the start", () => {
		expect(buildTimeblockEvent(timeblock({ endTime: "09:00" }))).not.toContain("DTEND");
	});

	it("builds overrides as single events without their recurring timeblock", () => {
		const ics = buildTimeblockEvent(timeblock({ syncIdHash: "override1", overrideFor: "tb1", date: "2026-11-02" }));
		expect(lines(ics)).toContain("UID:override1");
		expect(ics).not.toContain("RECURRENCE-ID");
	});
});

describe("buildResourceEvents", () => {
	const recurring = timeblock({ recurrence: "weekly", exceptionDates: ["2026-10-26"] });

	it("adds the project name as summary to events without description", () => {
		const events = buildResourceEvents({ payload: recurring, ics: null }, [], "Work");
		expect(lines(events)).toContain("SUMMARY:Work");
	});

	it("attaches overrides as exceptions of their recurring timeblock", () => {
		const override = timeblock({
			syncIdHash: "override1", overrideFor: "tb1", date: "2026-11-02", startTime: "11:00", endTime: "12:00", description: "Moved",
		});
		const events = buildResourceEvents(
			{ payload: recurring, ics: buildTimeblockEvent(recurring) },
			[{ payload: override, ics: buildTimeblockEvent(override) }],
			"Work",
		);
		const [main, exception] = events.split("END:VEVENT\r\n").filter(part => part).map(lines);
		expect(main).toContain("UID:tb1");
		expect(main).toContain("EXDATE:20261026T090000");
		expect(main).not.toContain("RDATE:20261102T090000");
		expect(exception).toEqual([
			"BEGIN:VEVENT",
			"UID:tb1",
			"DTSTAMP:20261001T120000Z",
			"LAST-MODIFIED:20261001T120000Z",
			"DTSTART:20261102T110000",
			"DTEND:20261102T120000",
			"SUMMARY:Moved",
			// The start of the occurrence that is replaced
			"RECURRENCE-ID:20261102T090000",
		]);
	});

	it("adds an RDATE for overrides that are not on an occurrence and removes EXDATEs of their day", () => {
		const onWrongWeekday = timeblock({ syncIdHash: "override1", overrideFor: "tb1", date: "2026-10-21" });
		const onExceptionDate = timeblock({ syncIdHash: "override2", overrideFor: "tb1", date: "2026-10-26" });
		const events = lines(buildResourceEvents(
			{ payload: recurring, ics: null },
			[{ payload: onWrongWeekday, ics: null }, { payload: onExceptionDate, ics: null }],
			"Work",
		));
		expect(events).toContain("RDATE:20261021T090000");
		expect(events).toContain("RECURRENCE-ID:20261021T090000");
		expect(events).not.toContain("EXDATE:20261026T090000");
		expect(events).not.toContain("RDATE:20261026T090000");
		expect(events).toContain("RECURRENCE-ID:20261026T090000");
	});

	it("only uses the newest override of a day", () => {
		const older = timeblock({ syncIdHash: "override1", overrideFor: "tb1", date: "2026-11-02", description: "Older", lastChange: 1 });
		const newer = timeblock({ syncIdHash: "override2", overrideFor: "tb1", date: "2026-11-02", description: "Newer", lastChange: 2 });
		const events = buildResourceEvents({ payload: recurring, ics: null }, [{ payload: older, ics: null }, { payload: newer, ics: null }], "Work");
		expect(events).toContain("SUMMARY:Newer");
		expect(events).not.toContain("SUMMARY:Older");
	});
});

describe("getResourceDays / overlapsRange", () => {
	it("returns the days of single and recurring timeblocks including their overrides", () => {
		expect(getResourceDays(timeblock({}), [])).toEqual({ start: "2026-10-19", end: "2026-10-19" });
		expect(getResourceDays(timeblock({ recurrence: "daily" }), [])).toEqual({ start: "2026-10-19", end: null });
		expect(getResourceDays(timeblock({ recurrence: "daily", endRecurrence: "2026-10-30" }), [timeblock({ date: "2026-11-02" })]))
			.toEqual({ start: "2026-10-19", end: "2026-11-02" });
	});

	it("checks the overlap with a day of tolerance", () => {
		const days = { start: "2026-10-19", end: "2026-10-19" };
		expect(overlapsRange(days, "2026-10-19", "2026-10-19")).toBe(true);
		expect(overlapsRange(days, "2026-10-20", "2026-10-25")).toBe(true);
		expect(overlapsRange(days, "2026-10-21", "2026-10-25")).toBe(false);
		expect(overlapsRange(days, "2026-10-10", "2026-10-17")).toBe(false);
		expect(overlapsRange({ start: "2026-10-19", end: null }, "2030-01-01", null)).toBe(true);
		expect(overlapsRange(days, null, null)).toBe(true);
	});
});
