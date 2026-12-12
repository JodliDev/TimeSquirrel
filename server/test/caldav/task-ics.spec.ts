import { describe, expect, it } from "vitest";
import { collectTaskChanges, generateTaskIcs, parseTaskIcs, TaskPayload } from "../../src/caldav/task-ics";
import { CalDavError } from "../../src/caldav/ics";
import { TASK_TABLE } from "../../src/services/sync.service";

function task(values: Partial<TaskPayload>): TaskPayload {
	return {
		syncIdHash: "task1",
		lastChange: Date.UTC(2026, 10, 1),
		title: "Write report",
		description: "",
		isDone: false,
		projectId: "project1",
		...values,
	};
}

function lines(ics: string): string[] {
	return ics.split("\r\n");
}

function vtodo(...properties: string[]): string {
	return [
		"BEGIN:VCALENDAR",
		"VERSION:2.0",
		"PRODID:-//Test//EN",
		"BEGIN:VTODO",
		"UID:task1",
		"DTSTAMP:20261101T000000Z",
		...properties,
		"END:VTODO",
		"END:VCALENDAR",
		"",
	].join("\r\n");
}

function expectCalDavError(action: () => unknown, status: number): void {
	try {
		action();
	} catch(error) {
		expect(error).toBeInstanceOf(CalDavError);
		expect((error as CalDavError).status).toBe(status);
		return;
	}
	throw new Error("Expected a CalDavError");
}

describe("generateTaskIcs", () => {
	it("generates an open todo", () => {
		const ics = generateTaskIcs(task({}));
		const icsLines = lines(ics);

		expect(icsLines[0]).toBe("BEGIN:VCALENDAR");
		expect(icsLines).toContain("BEGIN:VTODO");
		expect(icsLines).toContain("UID:task1");
		expect(icsLines).toContain("SUMMARY:Write report");
		expect(icsLines).toContain("STATUS:NEEDS-ACTION");
		expect(icsLines).toContain("DTSTAMP:20261101T000000Z");
		expect(ics).not.toContain("DESCRIPTION");
		expect(ics).not.toContain("COMPLETED");
		expect(ics.endsWith("END:VCALENDAR\r\n")).toBe(true);
	});

	it("generates a completed todo with description", () => {
		const icsLines = lines(generateTaskIcs(task({ isDone: true, description: "Details" })));
		expect(icsLines).toContain("DESCRIPTION:Details");
		expect(icsLines).toContain("STATUS:COMPLETED");
		expect(icsLines).toContain("COMPLETED:20261101T000000Z");
	});

	it("generates DTSTART as a date from the begin date", () => {
		expect(lines(generateTaskIcs(task({ beginDate: "2026-12-05" })))).toContain("DTSTART;VALUE=DATE:20261205");
		expect(generateTaskIcs(task({ beginDate: null }))).not.toContain("DTSTART");
	});

	it("generates CATEGORIES from the tags", () => {
		expect(lines(generateTaskIcs(task({ tags: ["Work"] })))).toContain("CATEGORIES:Work");
		expect(lines(generateTaskIcs(task({ tags: ["Work", "Urgent, really"] })))).toContain("CATEGORIES:Work,Urgent\\, really");
		expect(generateTaskIcs(task({ tags: [] }))).not.toContain("CATEGORIES");
		expect(generateTaskIcs(task({ tags: null }))).not.toContain("CATEGORIES");
	});
});

describe("parseTaskIcs", () => {
	it("is the opposite of generateTaskIcs", () => {
		const values = { title: "Write report", description: "Details", isDone: true, beginDate: "2026-12-05", tags: ["Work", "Urgent, really"] };
		expect(parseTaskIcs(generateTaskIcs(task(values)))).toEqual(values);
		expect(parseTaskIcs(generateTaskIcs(task({ isDone: false })))).toEqual({ title: "Write report", description: "", isDone: false, beginDate: null, tags: [] });
	});

	it("reads the done state from STATUS or COMPLETED", () => {
		expect(parseTaskIcs(vtodo("SUMMARY:A", "STATUS:IN-PROCESS")).isDone).toBe(false);
		expect(parseTaskIcs(vtodo("SUMMARY:A", "COMPLETED:20261101T000000Z")).isDone).toBe(true);
		expect(parseTaskIcs(vtodo("SUMMARY:A")).isDone).toBe(false);
	});

	it("ignores properties tasks cannot store", () => {
		expect(parseTaskIcs(vtodo("SUMMARY:A", "DUE:20261120T120000Z", "PRIORITY:1"))).toEqual({ title: "A", description: "", isDone: false, beginDate: null, tags: [] });
	});

	it("reads the day of DTSTART as begin date", () => {
		expect(parseTaskIcs(vtodo("SUMMARY:A", "DTSTART;VALUE=DATE:20261205")).beginDate).toBe("2026-12-05");
		expect(parseTaskIcs(vtodo("SUMMARY:A", "DTSTART:20261205T230000")).beginDate).toBe("2026-12-05");
	});

	it("reads the tags from all CATEGORIES properties", () => {
		expect(parseTaskIcs(vtodo("SUMMARY:A", "CATEGORIES:Work,Home", "CATEGORIES:Urgent")).tags).toEqual(["Work", "Home", "Urgent"]);
		expect(parseTaskIcs(vtodo("SUMMARY:A", "CATEGORIES: Work ,,Work", "CATEGORIES:")).tags).toEqual(["Work"]);
	});

	it("rejects unsupported todos", () => {
		expectCalDavError(() => parseTaskIcs("invalid"), 400);
		expectCalDavError(() => parseTaskIcs(vtodo("SUMMARY:A", "RRULE:FREQ=DAILY")), 403);
		const withEvent = vtodo("SUMMARY:A").replace("END:VCALENDAR", "BEGIN:VEVENT\r\nUID:e\r\nDTSTART:20261101T100000\r\nEND:VEVENT\r\nEND:VCALENDAR");
		expectCalDavError(() => parseTaskIcs(withEvent), 403);
	});
});

describe("collectTaskChanges", () => {
	it("creates a task payload in the project", () => {
		const changes = collectTaskChanges("task1", "project1", false, { title: "A", description: "B", isDone: true, beginDate: "2026-12-05", tags: ["Work"] });
		expect(changes.updates?.[TASK_TABLE]).toEqual([
			expect.objectContaining({ id: 0, syncIdHash: "task1", projectId: "project1", title: "A", description: "B", isDone: true, beginDate: "2026-12-05", tags: ["Work"] }),
		]);
	});
});
