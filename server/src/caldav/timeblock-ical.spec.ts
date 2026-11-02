import { describe, it, expect } from "vitest";
import { CalendarProject, parseHexColor, toHexColor } from "./project";
import { TimeblockPayload } from "./timeblock";
import { buildCalendarResources } from "./timeblock-ical";

function timeblock(syncIdHash: string, day: string, start: string, end: string, extra: Partial<TimeblockPayload> = {}): TimeblockPayload {
	return {
		syncIdHash,
		lastChange: Date.UTC(2026, 0, 1),
		description: "",
		date: day,
		startTime: start,
		endTime: end,
		recurrence: "none",
		endRecurrence: null,
		projectId: "project1",
		overrideFor: null,
		overrideDeletion: false,
		...extra,
	};
}

const projects = new Map<string, CalendarProject>([
	["project1", { syncIdHash: "project1", name: "Work", color: 0xFFE8742B }],
	["project2", { syncIdHash: "project2", name: "Private", color: 0xFF0000FF }],
]);

describe("buildCalendarResources", () => {
	it("should write floating times", () => {
		const resources = buildCalendarResources([timeblock("a", "2026-01-15", "09:00", "10:30", { recurrence: "daily" })], projects);

		expect(resources).toHaveLength(1);
		const ics = resources[0].ics;
		expect(ics).not.toContain("VTIMEZONE");
		expect(ics).toContain("DTSTART:20260115T090000\r\n");
		expect(ics).toContain("DTEND:20260115T103000\r\n");
		expect(ics).toContain("RRULE:FREQ=DAILY\r\n");
		expect(ics).toMatch(/DTSTAMP:\d{8}T\d{6}Z/);
		expect(resources[0].rangeStart).toBe(Date.UTC(2026, 0, 15, 9));
		expect(resources[0].rangeEnd).toBeNull();
	});

	it("should put timeblocks into the calendar of their project", () => {
		const [withDescription] = buildCalendarResources([timeblock("a", "2026-01-15", "09:00", "10:00", { description: "Meeting, important" })], projects);
		const [withoutDescription] = buildCalendarResources([timeblock("a", "2026-01-15", "09:00", "10:00", { projectId: "project2" })], projects);
		const withoutProject = buildCalendarResources([timeblock("a", "2026-01-15", "09:00", "10:00", { description: "Alone", projectId: "missing" })], projects);

		expect(withDescription).toEqual(expect.objectContaining({ calendarId: "project1", syncIdHash: "a", groupSyncIdHash: "a" }));
		expect(withDescription.ics).toContain("SUMMARY:Meeting\\, important\r\n");
		expect(withDescription.ics).not.toMatch(/CATEGORIES|COLOR/);
		expect(withoutDescription.calendarId).toBe("project2");
		expect(withoutDescription.ics).toContain("SUMMARY:Private\r\n");
		// The client deletes timeblocks with their project
		expect(withoutProject).toEqual([]);
	});

	it("should end the recurrence on the last occurrence of endRecurrence", () => {
		const resources = buildCalendarResources([
			timeblock("a", "2026-01-15", "09:00", "10:00", { recurrence: "daily", endRecurrence: "2026-07-01" }),
		], projects);

		expect(resources[0].ics).toContain("RRULE:FREQ=DAILY;UNTIL=20260701T090000\r\n");
		expect(resources[0].rangeEnd).toBe(Date.UTC(2026, 6, 1, 10));
	});

	it("should turn overrides into exceptions of the recurring timeblock", () => {
		const resources = buildCalendarResources([
			timeblock("a", "2026-01-15", "09:00", "10:00", { recurrence: "daily" }),
			timeblock("deleted", "2026-07-16", "09:00", "10:00", { overrideFor: "a", overrideDeletion: true }),
			timeblock("changed", "2026-07-15", "11:00", "12:00", { overrideFor: "a", description: "Changed" }),
		], projects);

		expect(resources).toHaveLength(1);
		const ics = resources[0].ics;
		expect(ics).toContain("EXDATE:20260716T090000\r\n");
		expect(ics).toContain("RECURRENCE-ID:20260715T090000\r\n");
		expect(ics).toContain("DTSTART:20260715T110000\r\n");
		expect(ics.match(/UID:a\r\n/g)).toHaveLength(2);
	});

	it("should move overrides of another project into the calendar of their project", () => {
		const resources = buildCalendarResources([
			timeblock("a", "2026-01-15", "09:00", "10:00", { recurrence: "daily" }),
			timeblock("other", "2026-07-15", "11:00", "12:00", { overrideFor: "a", description: "Elsewhere", projectId: "project2" }),
			timeblock("missing", "2026-07-16", "11:00", "12:00", { overrideFor: "a", projectId: "missing" }),
		], projects);

		expect(resources.map(({ calendarId, syncIdHash, groupSyncIdHash }) => ({ calendarId, syncIdHash, groupSyncIdHash }))).toEqual([
			{ calendarId: "project1", syncIdHash: "a", groupSyncIdHash: "a" },
			{ calendarId: "project2", syncIdHash: "other", groupSyncIdHash: "a" },
		]);
		const [series, other] = resources;
		expect(series.ics).toContain("EXDATE:20260715T090000\r\n");
		expect(series.ics).not.toContain("RECURRENCE-ID");
		// Overrides of deleted projects are deleted with them, so the regular occurrence is shown
		expect(series.ics).not.toContain("20260716");
		expect(other.ics).toContain("UID:other\r\n");
		expect(other.ics).toContain("DTSTART:20260715T110000\r\n");
		expect(other.ics).toContain("SUMMARY:Elsewhere\r\n");
		expect(other.ics).not.toMatch(/RRULE|RECURRENCE-ID/);
		expect(other.rangeStart).toBe(Date.UTC(2026, 6, 15, 11));
		expect(other.rangeEnd).toBe(Date.UTC(2026, 6, 15, 12));
	});

	it("should ignore overrides that do not replace an occurrence", () => {
		const resources = buildCalendarResources([
			// Thursday
			timeblock("a", "2026-01-15", "09:00", "10:00", { recurrence: "weekly" }),
			// Friday
			timeblock("wrongDay", "2026-01-16", "09:00", "10:00", { overrideFor: "a" }),
			timeblock("orphan", "2026-01-16", "09:00", "10:00", { overrideFor: "missing" }),
			timeblock("single", "2026-01-15", "09:00", "10:00"),
			timeblock("singleOverride", "2026-01-15", "11:00", "12:00", { overrideFor: "single" }),
		], projects);

		expect(resources.map(resource => resource.syncIdHash).sort()).toEqual(["a", "single"]);
		expect(resources.map(resource => resource.ics).join()).not.toMatch(/RECURRENCE-ID|EXDATE|T110000/);
	});

	it("should use the newest override of an occurrence", () => {
		const [resource] = buildCalendarResources([
			timeblock("a", "2026-01-15", "09:00", "10:00", { recurrence: "daily" }),
			timeblock("older", "2026-01-16", "11:00", "12:00", { overrideFor: "a", lastChange: 1000 }),
			timeblock("newer", "2026-01-16", "13:00", "14:00", { overrideFor: "a", lastChange: 2000 }),
		], projects);

		expect(resource.ics).toContain("DTSTART:20260116T130000\r\n");
		expect(resource.ics).not.toContain("DTSTART:20260116T110000");
	});

	it("should prefer changed occurrences over deleted ones like the client", () => {
		const [resource] = buildCalendarResources([
			timeblock("a", "2026-01-15", "09:00", "10:00", { recurrence: "daily" }),
			timeblock("changed", "2026-01-16", "11:00", "12:00", { overrideFor: "a", lastChange: 1000 }),
			timeblock("deleted", "2026-01-16", "09:00", "10:00", { overrideFor: "a", overrideDeletion: true, lastChange: 2000 }),
		], projects);

		expect(resource.ics).toContain("DTSTART:20260116T110000\r\n");
		expect(resource.ics).not.toContain("EXDATE");
	});

	it("should not render recurring timeblocks whose recurrence ends before their first occurrence", () => {
		const resources = buildCalendarResources([
			timeblock("a", "2026-01-15", "09:00", "10:00", { recurrence: "daily", endRecurrence: "2026-01-14" }),
		], projects);

		expect(resources).toEqual([]);
	});

	it("should fold long lines", () => {
		const [resource] = buildCalendarResources([timeblock("a", "2026-01-15", "09:00", "10:00", { description: "ä".repeat(100) })], projects);

		for(const line of resource.ics.split("\r\n")) {
			expect(Buffer.byteLength(line)).toBeLessThanOrEqual(75);
		}
		expect(resource.ics.replace(/\r\n /g, "")).toContain(`SUMMARY:${"ä".repeat(100)}`);
	});
});

describe("project colors", () => {
	it("should convert ARGB colors to calendar colors and back", () => {
		expect(toHexColor(0xFFE8742B)).toBe("#E8742B");
		expect(toHexColor(0xFF00000F)).toBe("#00000F");
		expect(parseHexColor("#e8742b")).toBe(0xFFE8742B);
		expect(parseHexColor("#E8742BFF")).toBe(0xFFE8742B);
		expect(parseHexColor("red")).toBeUndefined();
		expect(parseHexColor(undefined)).toBeUndefined();
	});
});
