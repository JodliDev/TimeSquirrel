import { describe, expect, it } from "vitest";
import { collectTaskChanges, generateTaskIcs, newTaskSortOrder, parseTaskIcs, TaskPayload } from "../../src/caldav/task-ics";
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

	it("generates COMPLETED from the complete date, or the last change if there is none", () => {
		const icsLines = lines(generateTaskIcs(task({ isDone: true, completeDate: Date.UTC(2026, 10, 3, 14, 30) })));
		expect(icsLines).toContain("COMPLETED:20261103T143000Z");
		expect(icsLines).toContain("DTSTAMP:20261101T000000Z");
		expect(generateTaskIcs(task({ isDone: false, completeDate: Date.UTC(2026, 10, 3) }))).not.toContain("COMPLETED");
	});

	it("generates PRIORITY unless it is undefined", () => {
		expect(lines(generateTaskIcs(task({ priority: 1 })))).toContain("PRIORITY:1");
		expect(lines(generateTaskIcs(task({ priority: 9 })))).toContain("PRIORITY:9");
		expect(generateTaskIcs(task({ priority: 0 }))).not.toContain("PRIORITY");
		expect(generateTaskIcs(task({ priority: null }))).not.toContain("PRIORITY");
	});

	it("generates X-APPLE-SORT-ORDER from the sort order", () => {
		expect(lines(generateTaskIcs(task({ sortOrder: 815000000 })))).toContain("X-APPLE-SORT-ORDER:815000000");
		expect(lines(generateTaskIcs(task({ sortOrder: -5 })))).toContain("X-APPLE-SORT-ORDER:-5");
		expect(lines(generateTaskIcs(task({ sortOrder: 0 })))).toContain("X-APPLE-SORT-ORDER:0");
		expect(generateTaskIcs(task({ sortOrder: null }))).not.toContain("X-APPLE-SORT-ORDER");
	});

	it("generates a VALARM with an absolute trigger from the reminder", () => {
		const icsLines = lines(generateTaskIcs(task({ reminderDate: Date.UTC(2026, 11, 9, 8, 30) })));
		expect(icsLines).toEqual(expect.arrayContaining(["BEGIN:VALARM", "ACTION:DISPLAY", "DESCRIPTION:Write report", "TRIGGER;VALUE=DATE-TIME:20261209T083000Z", "END:VALARM"]));
		expect(icsLines.indexOf("BEGIN:VALARM")).toBeLessThan(icsLines.indexOf("END:VTODO"));
		expect(generateTaskIcs(task({ reminderDate: null }))).not.toContain("VALARM");
	});

	it("generates DTSTART as a date from the begin date", () => {
		expect(lines(generateTaskIcs(task({ beginDate: "2026-12-05" })))).toContain("DTSTART;VALUE=DATE:20261205");
		expect(generateTaskIcs(task({ beginDate: null }))).not.toContain("DTSTART");
	});

	it("generates DUE as a date from the due date", () => {
		expect(lines(generateTaskIcs(task({ dueDate: "2026-12-10" })))).toContain("DUE;VALUE=DATE:20261210");
		expect(generateTaskIcs(task({ dueDate: null }))).not.toContain("DUE");
	});

	it("generates CATEGORIES from the tags", () => {
		expect(lines(generateTaskIcs(task({ tags: ["Work"] })))).toContain("CATEGORIES:Work");
		expect(lines(generateTaskIcs(task({ tags: ["Work", "Urgent, really"] })))).toContain("CATEGORIES:Work,Urgent\\, really");
		expect(generateTaskIcs(task({ tags: [] }))).not.toContain("CATEGORIES");
		expect(generateTaskIcs(task({ tags: null }))).not.toContain("CATEGORIES");
	});

	it("leaves out values with a wrong type or format", () => {
		const invalid = {
			title: 5,
			description: ["x"],
			completeDate: "yesterday",
			beginDate: "tomorrow",
			dueDate: {},
			reminderDate: 1e20,
			priority: 10,
			sortOrder: 1.5,
			tags: ["Work", 1, null],
		};
		const icsLines = lines(generateTaskIcs(task({ ...invalid, isDone: true } as unknown as Partial<TaskPayload>)));
		expect(icsLines).toContain("SUMMARY:");
		expect(icsLines).toContain("CATEGORIES:Work");
		// The last change replaces an invalid complete date
		expect(icsLines).toContain("COMPLETED:20261101T000000Z");
		for(const property of ["DESCRIPTION", "DTSTART", "DUE", "VALARM", "PRIORITY", "X-APPLE-SORT-ORDER"]) {
			expect(icsLines.join("\n")).not.toContain(property);
		}
		expect(lines(generateTaskIcs(task({ lastChange: "x" } as unknown as Partial<TaskPayload>)))).toContain("DTSTAMP:19700101T000000Z");
	});
});

describe("parseTaskIcs", () => {
	it("is the opposite of generateTaskIcs", () => {
		const values = { title: "Write report", description: "Details", isDone: true, completeDate: Date.UTC(2026, 10, 3, 14, 30), beginDate: "2026-12-05", dueDate: "2026-12-10", priority: 3, sortOrder: 815000000, tags: ["Work", "Urgent, really"], reminderDate: Date.UTC(2026, 11, 9, 8, 30) };
		expect(parseTaskIcs(generateTaskIcs(task(values)))).toEqual(values);
		expect(parseTaskIcs(generateTaskIcs(task({ isDone: false })))).toEqual({ title: "Write report", description: "", isDone: false, completeDate: null, beginDate: null, dueDate: null, priority: 0, sortOrder: null, tags: [], reminderDate: null });
	});

	it("reads the done state from STATUS or COMPLETED", () => {
		expect(parseTaskIcs(vtodo("SUMMARY:A", "STATUS:IN-PROCESS")).isDone).toBe(false);
		expect(parseTaskIcs(vtodo("SUMMARY:A", "COMPLETED:20261101T000000Z")).isDone).toBe(true);
		expect(parseTaskIcs(vtodo("SUMMARY:A")).isDone).toBe(false);
	});

	it("ignores properties tasks cannot store", () => {
		expect(parseTaskIcs(vtodo("SUMMARY:A", "PERCENT-COMPLETE:50", "X-UNKNOWN:1"))).toEqual({ title: "A", description: "", isDone: false, completeDate: null, beginDate: null, dueDate: null, priority: 0, sortOrder: null, tags: [], reminderDate: null });
	});

	it("reads the complete date from COMPLETED of done todos", () => {
		expect(parseTaskIcs(vtodo("SUMMARY:A", "STATUS:COMPLETED", "COMPLETED:20261103T143000Z")).completeDate).toBe(Date.UTC(2026, 10, 3, 14, 30));
		expect(parseTaskIcs(vtodo("SUMMARY:A", "COMPLETED:20261103T143000Z")).completeDate).toBe(Date.UTC(2026, 10, 3, 14, 30));
		expect(parseTaskIcs(vtodo("SUMMARY:A", "STATUS:COMPLETED")).completeDate).toBeNull();
		expect(parseTaskIcs(vtodo("SUMMARY:A", "STATUS:NEEDS-ACTION", "COMPLETED:20261103T143000Z")).completeDate).toBeNull();
	});

	it("reads PRIORITY and treats invalid values as undefined", () => {
		expect(parseTaskIcs(vtodo("SUMMARY:A", "PRIORITY:1")).priority).toBe(1);
		expect(parseTaskIcs(vtodo("SUMMARY:A", "PRIORITY:7")).priority).toBe(7);
		expect(parseTaskIcs(vtodo("SUMMARY:A")).priority).toBe(0);
		expect(parseTaskIcs(vtodo("SUMMARY:A", "PRIORITY:10")).priority).toBe(0);
		expect(parseTaskIcs(vtodo("SUMMARY:A", "PRIORITY:-1")).priority).toBe(0);
		expect(parseTaskIcs(vtodo("SUMMARY:A", "PRIORITY:high")).priority).toBe(0);
	});

	it("reads X-APPLE-SORT-ORDER and ignores it if it is not an integer", () => {
		expect(parseTaskIcs(vtodo("SUMMARY:A", "X-APPLE-SORT-ORDER:815000000")).sortOrder).toBe(815000000);
		expect(parseTaskIcs(vtodo("SUMMARY:A", "X-APPLE-SORT-ORDER:-3")).sortOrder).toBe(-3);
		expect(parseTaskIcs(vtodo("SUMMARY:A")).sortOrder).toBeNull();
		expect(parseTaskIcs(vtodo("SUMMARY:A", "X-APPLE-SORT-ORDER:")).sortOrder).toBeNull();
		expect(parseTaskIcs(vtodo("SUMMARY:A", "X-APPLE-SORT-ORDER:1.5")).sortOrder).toBeNull();
		expect(parseTaskIcs(vtodo("SUMMARY:A", "X-APPLE-SORT-ORDER:first")).sortOrder).toBeNull();
	});

	it("reads the day of DUE as due date", () => {
		expect(parseTaskIcs(vtodo("SUMMARY:A", "DUE;VALUE=DATE:20261210")).dueDate).toBe("2026-12-10");
		expect(parseTaskIcs(vtodo("SUMMARY:A", "DUE:20261210T230000")).dueDate).toBe("2026-12-10");
		expect(parseTaskIcs(vtodo("SUMMARY:A")).dueDate).toBeNull();
	});

	it("reads the earliest reminder that is a point in time", () => {
		const alarm = (...trigger: string[]) => ["BEGIN:VALARM", "ACTION:DISPLAY", "DESCRIPTION:A", ...trigger, "END:VALARM"];
		const parse = (...properties: string[]) => parseTaskIcs(vtodo("SUMMARY:A", ...properties)).reminderDate;
		expect(parse()).toBeNull();
		expect(parse(...alarm("TRIGGER;VALUE=DATE-TIME:20261209T083000Z"))).toBe(Date.UTC(2026, 11, 9, 8, 30));
		expect(parse(...alarm("TRIGGER;VALUE=DATE-TIME:20261209T083000Z"), ...alarm("TRIGGER;VALUE=DATE-TIME:20261208T083000Z"))).toBe(Date.UTC(2026, 11, 8, 8, 30));
		// Relative to DUE or DTSTART, if they are points in time
		expect(parse("DUE:20261210T120000Z", ...alarm("TRIGGER;RELATED=END:-PT1H"))).toBe(Date.UTC(2026, 11, 10, 11));
		expect(parse("DTSTART:20261210T120000Z", ...alarm("TRIGGER:PT15M"))).toBe(Date.UTC(2026, 11, 10, 12, 15));
		// Relative to a date or a floating time: the timezone is unknown
		expect(parse("DUE;VALUE=DATE:20261210", ...alarm("TRIGGER;RELATED=END:-PT1H"))).toBeUndefined();
		expect(parse("DTSTART:20261210T120000", ...alarm("TRIGGER:-PT1H"))).toBeUndefined();
		expect(parse(...alarm("TRIGGER;VALUE=DATE-TIME:20261209T083000"))).toBeUndefined();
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
		const changes = collectTaskChanges("task1", "project1", false, { title: "A", description: "B", isDone: true, completeDate: 1000, beginDate: "2026-12-05", dueDate: "2026-12-06", priority: 5, sortOrder: 7, tags: ["Work"], reminderDate: 5000 });
		expect(changes.updates?.[TASK_TABLE]).toEqual([
			expect.objectContaining({ id: 0, syncIdHash: "task1", projectId: "project1", title: "A", description: "B", isDone: true, completeDate: 1000, beginDate: "2026-12-05", dueDate: "2026-12-06", priority: 5, sortOrder: 7, tags: ["Work"], reminderDate: 5000 }),
		]);
	});

	it("completes done tasks without a complete date now", () => {
		const values = { title: "A", description: "", beginDate: null, dueDate: null, priority: 0, sortOrder: null, tags: [], reminderDate: null };
		const before = Date.now();
		const done = collectTaskChanges("task1", "project1", false, { ...values, isDone: true, completeDate: null }).updates?.[TASK_TABLE][0] as TaskPayload;
		expect(done.completeDate).toBeGreaterThanOrEqual(before);
		expect(done.completeDate).toBe(done.lastChange);
		const open = collectTaskChanges("task1", "project1", false, { ...values, isDone: false, completeDate: null }).updates?.[TASK_TABLE][0] as TaskPayload;
		expect(open.completeDate).toBeNull();
	});

	it("sorts new tasks without sort order after older ones, like Apple Reminders", () => {
		expect(newTaskSortOrder(Date.UTC(2001, 0, 1))).toBe(0);
		expect(newTaskSortOrder(Date.UTC(2026, 10, 1, 0, 0, 1, 999))).toBe((Date.UTC(2026, 10, 1) - Date.UTC(2001, 0, 1)) / 1000 + 1);
		const values = { title: "A", description: "", isDone: false, completeDate: null, beginDate: null, dueDate: null, priority: 0, sortOrder: null, tags: [], reminderDate: null };
		const before = newTaskSortOrder(Date.now());
		const created = collectTaskChanges("task1", "project1", false, values).updates?.[TASK_TABLE][0] as TaskPayload;
		expect(created.sortOrder).toBeGreaterThanOrEqual(before);
		expect(created.sortOrder).toBeLessThanOrEqual(newTaskSortOrder(Date.now()));
	});

	it("keeps the values of an existing task that the ics does not have", () => {
		const existing = task({ isDone: true, completeDate: 1000, sortOrder: 42, priority: 1 });
		const values = { title: "B", description: "", isDone: true, completeDate: null, beginDate: null, dueDate: null, priority: 0, sortOrder: null, tags: [], reminderDate: null };
		const changed = collectTaskChanges("task1", "project1", false, values, { ...existing, unknownValue: "kept" } as TaskPayload).updates?.[TASK_TABLE][0];
		expect(changed).toEqual(expect.objectContaining({ title: "B", priority: 0, completeDate: 1000, sortOrder: 42, unknownValue: "kept" }));

		const withValues = collectTaskChanges("task1", "project1", false, { ...values, completeDate: 2000, sortOrder: 3 }, existing).updates?.[TASK_TABLE][0];
		expect(withValues).toEqual(expect.objectContaining({ completeDate: 2000, sortOrder: 3 }));

		// A task that is done again is completed now
		const reopened = { ...existing, isDone: false, completeDate: null };
		const doneAgain = collectTaskChanges("task1", "project1", false, values, reopened).updates?.[TASK_TABLE][0] as TaskPayload;
		expect(doneAgain.completeDate).toBe(doneAgain.lastChange);
	});

	it("keeps the reminder of an existing task if the reminders of the ics cannot be converted", () => {
		const existing = task({ reminderDate: 1000 });
		const values = { title: "A", description: "", isDone: false, completeDate: null, beginDate: null, dueDate: null, priority: 0, sortOrder: null, tags: [] };
		const reminderOf = (reminderDate: number | null | undefined) =>
			(collectTaskChanges("task1", "project1", false, { ...values, reminderDate }, existing).updates?.[TASK_TABLE][0] as TaskPayload).reminderDate;
		expect(reminderOf(undefined)).toBe(1000);
		expect(reminderOf(null)).toBeNull();
		expect(reminderOf(2000)).toBe(2000);
		expect((collectTaskChanges("task1", "project1", false, { ...values, reminderDate: undefined }).updates?.[TASK_TABLE][0] as TaskPayload).reminderDate).toBeNull();
	});
});
