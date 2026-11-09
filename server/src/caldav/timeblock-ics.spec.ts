import { describe, expect, it } from "vitest";
import { generateTimeblockIcs, isMergedOverride, TimeblockPayload } from "./timeblock-ics";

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
		expect(lines(generateTimeblockIcs(timeblock({ recurrence: "daily" })))).toContain("RRULE:FREQ=DAILY");
		expect(lines(generateTimeblockIcs(timeblock({ recurrence: "weekly", endRecurrence: "2026-12-31" }))))
			.toContain("RRULE:FREQ=WEEKLY;UNTIL=20261231T235959");
	});

	it("merges overrides of the same project and excludes exceptionDates", () => {
		const main = timeblock({ recurrence: "weekly", exceptionDates: ["2026-11-16", "2026-11-23", "2026-11-30"] });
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
		expect(isMergedOverride(timeblock({ recurrence: "daily" }), override)).toBe(true);
		expect(isMergedOverride(timeblock({ recurrence: "daily", projectId: "other" }), override)).toBe(false);
		expect(isMergedOverride(timeblock({ recurrence: "none" }), override)).toBe(false);
	});
});
