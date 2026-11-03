import ICAL from "ical.js";
import { describe, it, expect } from "vitest";
import { CalendarProject, parseHexColor, toHexColor } from "./project";
import { TimeblockPayload } from "./timeblock";
import { buildEvents, TimeblockEvent, wrapCalendar } from "./timeblock-ical";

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

/**
 * Returns the VEVENTs of all shown entries of [timeblocks], keyed by syncIdHash
 */
function build(timeblocks: TimeblockPayload[]): Map<string, TimeblockEvent> {
	const events = buildEvents(timeblocks, projects);
	expect(events.map(event => event.syncIdHash)).toEqual(timeblocks.map(entry => entry.syncIdHash));
	return new Map(events.filter(event => event.ics !== null).map(event => [event.syncIdHash, event]));
}

/**
 * Returns the resources of [timeblocks] (all VEVENTs of a resource), keyed by resourceId
 */
function buildResources(timeblocks: TimeblockPayload[]): Map<string, string> {
	const resources = new Map<string, string>();
	for(const event of build(timeblocks).values()) {
		resources.set(event.resourceId!, (resources.get(event.resourceId!) ?? "") + event.ics);
	}
	return resources;
}

describe("buildEvents", () => {
	it("should write floating times", () => {
		const event = build([timeblock("a", "2026-01-15", "09:00", "10:30", { recurrence: "daily" })]).get("a")!;

		expect(event.resourceId).toBe("a");
		expect(event.ics).toMatch(/^BEGIN:VEVENT\r\n[\s\S]*END:VEVENT\r\n$/);
		expect(event.ics).not.toContain("VTIMEZONE");
		expect(event.ics).toContain("DTSTART:20260115T090000\r\n");
		expect(event.ics).toContain("DTEND:20260115T103000\r\n");
		expect(event.ics).toContain("RRULE:FREQ=DAILY\r\n");
		expect(event.ics).toMatch(/DTSTAMP:\d{8}T\d{6}Z/);
		expect(event.rangeStart).toBe(Date.UTC(2026, 0, 15, 9));
		expect(event.rangeEnd).toBeNull();
	});

	it("should use the project name as summary of timeblocks without description", () => {
		const withDescription = build([timeblock("a", "2026-01-15", "09:00", "10:00", { description: "Meeting, important" })]).get("a")!;
		const withoutDescription = build([timeblock("a", "2026-01-15", "09:00", "10:00", { projectId: "project2" })]).get("a")!;
		const withoutProject = build([timeblock("a", "2026-01-15", "09:00", "10:00", { description: "Alone", projectId: "missing" })]);

		expect(withDescription.ics).toContain("SUMMARY:Meeting\\, important\r\n");
		expect(withDescription.ics).not.toMatch(/CATEGORIES|COLOR/);
		expect(withoutDescription.ics).toContain("SUMMARY:Private\r\n");
		// The client deletes timeblocks with their project
		expect(withoutProject.size).toBe(0);
	});

	it("should end the recurrence on the last occurrence of endRecurrence", () => {
		const event = build([
			timeblock("a", "2026-01-15", "09:00", "10:00", { recurrence: "daily", endRecurrence: "2026-07-01" }),
		]).get("a")!;

		expect(event.ics).toContain("RRULE:FREQ=DAILY;UNTIL=20260701T090000\r\n");
		expect(event.rangeEnd).toBe(Date.UTC(2026, 6, 1, 10));
	});

	it("should turn overrides into exceptions of the recurring timeblock", () => {
		const events = build([
			timeblock("a", "2026-01-15", "09:00", "10:00", { recurrence: "daily" }),
			timeblock("deleted", "2026-07-16", "09:00", "10:00", { overrideFor: "a", overrideDeletion: true }),
			timeblock("changed", "2026-07-15", "11:00", "12:00", { overrideFor: "a", description: "Changed" }),
		]);

		expect([...events.keys()].sort()).toEqual(["a", "changed"]);
		expect(events.get("a")!.ics).toContain("EXDATE:20260716T090000\r\n");
		const exception = events.get("changed")!;
		expect(exception.resourceId).toBe("a");
		expect(exception.ics).toContain("UID:a\r\n");
		expect(exception.ics).toContain("RECURRENCE-ID:20260715T090000\r\n");
		expect(exception.ics).toContain("DTSTART:20260715T110000\r\n");
		expect(exception.rangeStart).toBe(Date.UTC(2026, 6, 15, 11));
		expect(exception.rangeEnd).toBe(Date.UTC(2026, 6, 15, 12));
	});

	it("should move overrides of another project into a resource in the calendar of their project", () => {
		const events = build([
			timeblock("a", "2026-01-15", "09:00", "10:00", { recurrence: "daily" }),
			timeblock("other", "2026-07-15", "11:00", "12:00", { overrideFor: "a", description: "Elsewhere", projectId: "project2" }),
			timeblock("missing", "2026-07-16", "11:00", "12:00", { overrideFor: "a", projectId: "missing" }),
		]);

		expect([...events.values()].map(({ syncIdHash, resourceId }) => ({ syncIdHash, resourceId }))).toEqual([
			{ syncIdHash: "a", resourceId: "a" },
			{ syncIdHash: "other", resourceId: "other" },
		]);
		const series = events.get("a")!.ics!;
		const other = events.get("other")!.ics!;
		expect(series).toContain("EXDATE:20260715T090000\r\n");
		// Overrides of deleted projects are deleted with them, so the regular occurrence is shown
		expect(series).not.toContain("20260716");
		expect(other).toContain("UID:other\r\n");
		expect(other).toContain("DTSTART:20260715T110000\r\n");
		expect(other).toContain("SUMMARY:Elsewhere\r\n");
		expect(other).not.toMatch(/RRULE|RECURRENCE-ID/);
	});

	it("should not show overrides that do not replace an occurrence", () => {
		const resources = buildResources([
			// Thursday
			timeblock("a", "2026-01-15", "09:00", "10:00", { recurrence: "weekly" }),
			// Friday
			timeblock("wrongDay", "2026-01-16", "09:00", "10:00", { overrideFor: "a" }),
			timeblock("orphan", "2026-01-16", "09:00", "10:00", { overrideFor: "missing" }),
			timeblock("single", "2026-01-15", "09:00", "10:00"),
			timeblock("singleOverride", "2026-01-15", "11:00", "12:00", { overrideFor: "single" }),
		]);

		expect([...resources.keys()].sort()).toEqual(["a", "single"]);
		expect([...resources.values()].join()).not.toMatch(/RECURRENCE-ID|EXDATE|T110000/);
	});

	it("should use the newest override of an occurrence", () => {
		const resources = buildResources([
			timeblock("a", "2026-01-15", "09:00", "10:00", { recurrence: "daily" }),
			timeblock("older", "2026-01-16", "11:00", "12:00", { overrideFor: "a", lastChange: 1000 }),
			timeblock("newer", "2026-01-16", "13:00", "14:00", { overrideFor: "a", lastChange: 2000 }),
		]);

		expect(resources.get("a")).toContain("DTSTART:20260116T130000\r\n");
		expect(resources.get("a")).not.toContain("DTSTART:20260116T110000");
	});

	it("should prefer changed occurrences over deleted ones like the client", () => {
		const resources = buildResources([
			timeblock("a", "2026-01-15", "09:00", "10:00", { recurrence: "daily" }),
			timeblock("changed", "2026-01-16", "11:00", "12:00", { overrideFor: "a", lastChange: 1000 }),
			timeblock("deleted", "2026-01-16", "09:00", "10:00", { overrideFor: "a", overrideDeletion: true, lastChange: 2000 }),
		]);

		expect(resources.get("a")).toContain("DTSTART:20260116T110000\r\n");
		expect(resources.get("a")).not.toContain("EXDATE");
	});

	it("should not show recurring timeblocks whose recurrence ends before their first occurrence", () => {
		const events = build([
			timeblock("a", "2026-01-15", "09:00", "10:00", { recurrence: "daily", endRecurrence: "2026-01-14" }),
		]);

		expect(events.size).toBe(0);
	});

	it("should fold long lines", () => {
		const ics = build([timeblock("a", "2026-01-15", "09:00", "10:00", { description: "ä".repeat(100) })]).get("a")!.ics!;

		for(const line of ics.split("\r\n")) {
			expect(Buffer.byteLength(line)).toBeLessThanOrEqual(75);
		}
		expect(ics.replace(/\r\n /g, "")).toContain(`SUMMARY:${"ä".repeat(100)}`);
	});
});

describe("wrapCalendar", () => {
	it("should combine VEVENTs into a calendar", () => {
		const events = [...build([
			timeblock("a", "2026-01-15", "09:00", "10:00", { recurrence: "daily" }),
			timeblock("changed", "2026-01-16", "11:00", "12:00", { overrideFor: "a" }),
		]).values()].map(event => event.ics!);
		const calendar = wrapCalendar(events);

		expect(calendar).toMatch(/^BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:[^\r]+\r\nCALSCALE:GREGORIAN\r\nBEGIN:VEVENT\r\n/);
		expect(calendar).toMatch(/END:VEVENT\r\nBEGIN:VEVENT\r\n/);
		expect(calendar).toMatch(/END:VEVENT\r\nEND:VCALENDAR\r\n$/);
		expect(new ICAL.Component(ICAL.parse(calendar)).getAllSubcomponents("vevent")).toHaveLength(2);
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
