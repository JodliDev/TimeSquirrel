import { buildCalendarResources, isValidTimezone, ProjectPayload, TimeblockPayload } from "./timeblock-ical";

const VIENNA = "Europe/Vienna";

/**
 * Creates a timeblock the same way the client does: [date] is local midnight, start and end times are on the same day
 */
function timeblock(syncIdHash: string, day: string, start: string, end: string, extra: Partial<TimeblockPayload> = {}): TimeblockPayload {
	const local = (time: string) => new Date(`${day}T${time}:00${offset(day)}`).getTime();
	return {
		syncIdHash,
		lastChange: Date.UTC(2026, 0, 1),
		description: "",
		date: local("00:00"),
		startTime: local(start),
		endTime: local(end),
		recurrence: "none",
		endRecurrence: null,
		projectId: "project1",
		overrideFor: null,
		overrideDeletion: false,
		...extra,
	};
}

// UTC offset of Europe/Vienna for the dates used in these tests
function offset(day: string): string {
	const month = Number(day.substring(5, 7));
	return month >= 4 && month <= 10 ? "+02:00" : "+01:00";
}

function localMidnight(day: string): number {
	return new Date(`${day}T00:00:00${offset(day)}`).getTime();
}

const projects = new Map<string, ProjectPayload>([["project1", { syncIdHash: "project1", name: "Work" }]]);

describe("buildCalendarResources", () => {
	it("should keep the wall clock time of recurring timeblocks across daylight saving time", () => {
		const resources = buildCalendarResources([timeblock("a", "2026-01-15", "09:00", "10:30", { recurrence: "daily" })], projects, VIENNA);

		expect(resources).toHaveLength(1);
		const ics = resources[0].ics;
		expect(ics).toContain("BEGIN:VTIMEZONE");
		expect(ics).toContain("DTSTART;TZID=Europe/Vienna:20260115T090000");
		expect(ics).toContain("DTEND;TZID=Europe/Vienna:20260115T103000");
		expect(ics).toContain("RRULE:FREQ=DAILY\r\n");
		expect(resources[0].rangeEnd).toBeNull();
	});

	it("should use UTC without a time zone", () => {
		const resources = buildCalendarResources([timeblock("a", "2026-01-15", "09:00", "10:00", { recurrence: "weekly" })], projects, "");

		const ics = resources[0].ics;
		expect(ics).not.toContain("VTIMEZONE");
		expect(ics).toContain("DTSTART:20260115T080000Z");
		expect(ics).toContain("RRULE:FREQ=WEEKLY\r\n");
	});

	it("should create a summary from project and description", () => {
		const [withDescription] = buildCalendarResources([timeblock("a", "2026-01-15", "09:00", "10:00", { description: "Meeting, important" })], projects, VIENNA);
		const [withoutDescription] = buildCalendarResources([timeblock("a", "2026-01-15", "09:00", "10:00")], projects, VIENNA);
		const [withoutProject] = buildCalendarResources([timeblock("a", "2026-01-15", "09:00", "10:00", { description: "Alone", projectId: "missing" })], projects, VIENNA);

		expect(withDescription.ics).toContain("SUMMARY:Work - Meeting\\, important");
		expect(withoutDescription.ics).toContain("SUMMARY:Work\r\n");
		expect(withoutProject.ics).toContain("SUMMARY:Alone\r\n");
	});

	it("should end the recurrence on the last occurrence of endRecurrence (in UTC)", () => {
		const resources = buildCalendarResources([
			timeblock("a", "2026-01-15", "09:00", "10:00", { recurrence: "daily", endRecurrence: localMidnight("2026-07-01") }),
		], projects, VIENNA);

		expect(resources[0].ics).toContain("RRULE:FREQ=DAILY;UNTIL=20260701T070000Z");
		expect(resources[0].rangeEnd).toBe(new Date("2026-07-01T10:00:00+02:00").getTime());
	});

	it("should turn overrides into exceptions of the recurring timeblock", () => {
		const resources = buildCalendarResources([
			timeblock("a", "2026-01-15", "09:00", "10:00", { recurrence: "daily" }),
			timeblock("deleted", "2026-07-16", "09:00", "10:00", { overrideFor: "a", overrideDeletion: true }),
			timeblock("moved", "2026-07-15", "11:00", "12:00", { overrideFor: "a", description: "Moved", projectId: "project2" }),
		], projects, VIENNA);

		expect(resources).toHaveLength(1);
		const ics = resources[0].ics;
		expect(ics).toContain("EXDATE;TZID=Europe/Vienna:20260716T090000");
		expect(ics).toContain("RECURRENCE-ID;TZID=Europe/Vienna:20260715T090000");
		expect(ics).toContain("DTSTART;TZID=Europe/Vienna:20260715T110000");
		expect(ics.match(/UID:a\r\n/g)).toHaveLength(2);
		expect(resources[0].projectSyncIdHashes.sort()).toEqual(["project1", "project2"]);
	});

	it("should create standalone resources for overrides that do not match an occurrence", () => {
		const resources = buildCalendarResources([
			// Thursday
			timeblock("a", "2026-01-15", "09:00", "10:00", { recurrence: "weekly" }),
			// Friday
			timeblock("wrongDay", "2026-01-16", "09:00", "10:00", { overrideFor: "a" }),
			timeblock("orphan", "2026-01-16", "09:00", "10:00", { overrideFor: "missing" }),
			timeblock("orphanDeletion", "2026-01-16", "09:00", "10:00", { overrideFor: "missing", overrideDeletion: true }),
		], projects, VIENNA);

		expect(resources.map(resource => [resource.syncIdHash, resource.groupSyncIdHash]).sort()).toEqual([
			["a", "a"],
			["orphan", "missing"],
			["wrongDay", "a"],
		]);
		expect(resources.find(resource => resource.syncIdHash === "a")!.ics).not.toContain("RECURRENCE-ID");
	});

	it("should replace non recurring timeblocks that have an override", () => {
		const resources = buildCalendarResources([
			timeblock("a", "2026-01-15", "09:00", "10:00"),
			timeblock("override", "2026-01-15", "11:00", "12:00", { overrideFor: "a" }),
			timeblock("b", "2026-01-15", "09:00", "10:00"),
			timeblock("deletion", "2026-01-15", "09:00", "10:00", { overrideFor: "b", overrideDeletion: true }),
		], projects, VIENNA);

		expect(resources.map(resource => resource.syncIdHash)).toEqual(["override"]);
	});

	it("should fold long lines", () => {
		const [resource] = buildCalendarResources([timeblock("a", "2026-01-15", "09:00", "10:00", { description: "ä".repeat(100) })], projects, VIENNA);

		for(const line of resource.ics.split("\r\n")) {
			expect(Buffer.byteLength(line)).toBeLessThanOrEqual(75);
		}
		expect(resource.ics.replace(/\r\n /g, "")).toContain(`SUMMARY:Work - ${"ä".repeat(100)}`);
	});
});

describe("isValidTimezone", () => {
	it("should only accept IANA time zones", () => {
		expect(isValidTimezone(VIENNA)).toBe(true);
		expect(isValidTimezone("UTC")).toBe(true);
		expect(isValidTimezone("Not/AZone")).toBe(false);
	});
});
