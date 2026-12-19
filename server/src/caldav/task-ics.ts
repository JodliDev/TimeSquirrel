import ICAL from "ical.js";
import { SyncChanges, TASK_TABLE } from "../services/sync.service";
import { createVCalendar, definedZone, formatDate, getOnlyComponents, parseVCalendar, unsupported, vCalendarToString, wallClock } from "./ics";

const STATUS_COMPLETED = "COMPLETED";
const STATUS_NEEDS_ACTION = "NEEDS-ACTION";
/** 2001-01-01T00:00:00Z, the reference date of Apple */
const APPLE_EPOCH = Date.UTC(2001, 0, 1);

/**
 * Sort order of a task created at [time] (milliseconds since epoch): the seconds since 2001-01-01, like Apple Reminders does,
 * so that new tasks are sorted after older ones (must match `newTaskSortOrder()` of the client)
 */
export function newTaskSortOrder(time: number): number {
	return Math.floor((time - APPLE_EPOCH) / 1000);
}

/** Payload of a task as sent by the client (see `client/lib/database/tables.dart`) */
export interface TaskPayload {
	syncIdHash: string;
	lastChange: number;
	title: string;
	description?: string | null;
	isDone?: boolean | null;
	/** When the task was marked as done (milliseconds since epoch). Synced as COMPLETED */
	completeDate?: number | null;
	/** First day (`YYYY-MM-DD`) the task is shown on. Synced as DTSTART */
	beginDate?: string | null;
	/** Last day (`YYYY-MM-DD`) the task should be done on. Synced as DUE */
	dueDate?: string | null;
	/** When the user is reminded of the task (milliseconds since epoch). Synced as a VALARM with an absolute TRIGGER */
	reminderDate?: number | null;
	/** Priority as in CalDav: 0 is undefined, 1 the highest and 9 the lowest. Synced as PRIORITY */
	priority?: number | null;
	/** Position of the task in its project (ascending, ties are sorted by creation). Synced as X-APPLE-SORT-ORDER */
	sortOrder?: number | null;
	/** Tags of the task. Synced as CATEGORIES */
	tags?: string[] | null;
	/** syncIdHash of the project */
	projectId: string;
}

/**
 * Task values that can be read from an ics. [sortOrder] is null if the ics has none.
 * [reminderDate] is null if the ics has no VALARM, and undefined if it has VALARMs, but none of them can be converted
 * into a point in time (see {@link parseReminder}).
 */
export type ParsedTask = Required<Pick<TaskPayload, "title" | "description" | "isDone" | "completeDate" | "beginDate" | "dueDate" | "priority" | "sortOrder">>
	& { tags: string[]; reminderDate: number | null | undefined };

/** [value] if it is a string, otherwise an empty string */
function textOf(value: unknown): string {
	return typeof value === "string" ? value : "";
}

/** The UTC time of [value] (milliseconds since epoch), or null if it is not a point in time (or 0) */
function timeOf(value: unknown): ICAL.Time | null {
	const date = new Date(typeof value === "number" && value !== 0 ? value : NaN);
	return Number.isNaN(date.getTime()) ? null : ICAL.Time.fromJSDate(date, true);
}

/** The date of [value] (`YYYY-MM-DD`), or null if it has another format */
function dateOf(value: unknown): ICAL.Time | null {
	return typeof value === "string" && /^\d{4}-\d{2}-\d{2}$/.test(value) ? ICAL.Time.fromDateString(value) : null;
}

/**
 * Generates the ics of the CalDav vtodo of [task] (see {@link parseTaskIcs} for the opposite direction).
 * The payload comes from clients, so values with a wrong type or format are left out (or replaced by defaults).
 */
export function generateTaskIcs(task: TaskPayload): string {
	const vcalendar = createVCalendar();
	const vtodo = new ICAL.Component("vtodo");
	const lastChange = timeOf(task.lastChange) ?? ICAL.Time.fromJSDate(new Date(0), true);
	const title = textOf(task.title);

	vtodo.addPropertyWithValue("uid", task.syncIdHash);
	vtodo.addPropertyWithValue("dtstamp", lastChange);
	vtodo.addPropertyWithValue("summary", title);
	const description = textOf(task.description);
	if(description) {
		vtodo.addPropertyWithValue("description", description);
	}
	const beginDate = dateOf(task.beginDate);
	if(beginDate) {
		vtodo.addPropertyWithValue("dtstart", beginDate);
	}
	const dueDate = dateOf(task.dueDate);
	if(dueDate) {
		vtodo.addPropertyWithValue("due", dueDate);
	}
	const priority = task.priority;
	if(Number.isInteger(priority) && priority! >= 1 && priority! <= 9) {
		vtodo.addPropertyWithValue("priority", priority!);
	}
	if(Number.isSafeInteger(task.sortOrder)) {
		vtodo.addPropertyWithValue("x-apple-sort-order", String(task.sortOrder));
	}
	const tags = Array.isArray(task.tags) ? task.tags.filter((tag) => typeof tag === "string") : [];
	if(tags.length) {
		const categories = new ICAL.Property("categories", vtodo);
		categories.setValues(tags);
		vtodo.addProperty(categories);
	}
	vtodo.addPropertyWithValue("status", task.isDone ? STATUS_COMPLETED : STATUS_NEEDS_ACTION);
	if(task.isDone) {
		// Tasks that were done before the complete date was stored do not have one, so the last change is the best approximation
		vtodo.addPropertyWithValue("completed", timeOf(task.completeDate) ?? lastChange);
	}
	const reminder = timeOf(task.reminderDate);
	if(reminder) {
		vtodo.addSubcomponent(createReminderAlarm(reminder, title));
	}
	vcalendar.addSubcomponent(vtodo);
	return vCalendarToString(vcalendar);
}

/**
 * Reads the task values of a CalDav vtodo (see {@link generateTaskIcs} for the opposite direction).
 * Properties that tasks cannot store (like PERCENT-COMPLETE) are ignored.
 * An X-APPLE-SORT-ORDER that is not an integer is ignored.
 * The earliest VALARM that can be converted into a point in time becomes the reminder (see {@link parseReminder}).
 * A PRIORITY that is not a number from 0 to 9 is read as 0 (undefined).
 * Tasks only store the day of DTSTART and DUE, so the time of a DATE-TIME DTSTART or DUE is dropped.
 * COMPLETED is only read for done tasks (see {@link collectTaskChanges} for done tasks without it).
 * The values of all CATEGORIES properties become the tags (without empty and duplicate values).
 * Throws a {@link CalDavError} if the ics is invalid or uses features tasks do not support.
 */
export function parseTaskIcs(ics: string | ICAL.Component): ParsedTask {
	const vcalendar = typeof ics === "string" ? parseVCalendar(ics) : ics;
	const vtodos = getOnlyComponents(vcalendar, "vtodo");
	if(vtodos.length !== 1) {
		throw unsupported("Exactly one VTODO is required");
	}
	const vtodo = vtodos[0];
	if(vtodo.hasProperty("rrule") || vtodo.hasProperty("rdate") || vtodo.hasProperty("recurrence-id")) {
		throw unsupported("Recurring tasks are not supported");
	}

	const status = (vtodo.getFirstPropertyValue("status") as string | null)?.toUpperCase();
	const start = vtodo.getFirstPropertyValue("dtstart") as ICAL.Time | null;
	const due = vtodo.getFirstPropertyValue("due") as ICAL.Time | null;
	const completed = vtodo.getFirstPropertyValue("completed") as ICAL.Time | null;
	const isDone = status === STATUS_COMPLETED || (status === undefined && completed !== null);
	return {
		title: (vtodo.getFirstPropertyValue("summary") as string | null) ?? "",
		description: (vtodo.getFirstPropertyValue("description") as string | null) ?? "",
		isDone,
		completeDate: isDone && completed ? completed.toJSDate().getTime() : null,
		beginDate: start ? formatDate(wallClock(start, definedZone(start))) : null,
		dueDate: due ? formatDate(wallClock(due, definedZone(due))) : null,
		priority: parsePriority(vtodo),
		sortOrder: parseSortOrder(vtodo),
		tags: parseCategories(vtodo),
		reminderDate: parseReminder(vtodo, start, due),
	};
}

/** A VALARM that shows [title] at [time] */
function createReminderAlarm(time: ICAL.Time, title: string): ICAL.Component {
	const valarm = new ICAL.Component("valarm");
	valarm.addPropertyWithValue("action", "DISPLAY");
	valarm.addPropertyWithValue("description", title || "Reminder");
	// Setting a time makes it a DATE-TIME trigger (ical.js adds VALUE=DATE-TIME)
	const trigger = new ICAL.Property("trigger", valarm);
	trigger.setValue(time);
	valarm.addProperty(trigger);
	return valarm;
}

/** Milliseconds since epoch of [time], or null if it is not a point in time (a date, or a floating time without timezone) */
function toInstant(time: ICAL.Time | null): number | null {
	if(!time || time.isDate || (time.zone !== ICAL.Timezone.utcTimezone && !definedZone(time))) {
		return null;
	}
	return time.toJSDate().getTime();
}

/**
 * The earliest point in time of the VALARMs of [vtodo]: absolute triggers, and triggers relative to DTSTART ([start])
 * or DUE ([due]) if that is a point in time. Tasks only store days, so triggers relative to a date cannot be converted
 * (the timezone of the user is unknown).
 * Returns null if there is no VALARM, and undefined if none of the VALARMs could be converted.
 */
function parseReminder(vtodo: ICAL.Component, start: ICAL.Time | null, due: ICAL.Time | null): number | null | undefined {
	const alarms = vtodo.getAllSubcomponents("valarm");
	if(alarms.length === 0) {
		return null;
	}
	const times: number[] = [];
	for(const alarm of alarms) {
		const trigger = alarm.getFirstProperty("trigger");
		const value = trigger?.getFirstValue();
		if(value instanceof ICAL.Time) {
			const time = toInstant(value);
			if(time !== null) times.push(time);
		} else if(value instanceof ICAL.Duration) {
			const related = String(trigger?.getParameter("related") ?? "START").toUpperCase();
			const base = toInstant(related === "END" ? due : start);
			if(base !== null) times.push(base + value.toSeconds() * 1000);
		}
	}
	return times.length ? Math.min(...times) : undefined;
}

/** PRIORITY of [vtodo], or 0 (undefined) if it is missing or invalid */
function parsePriority(vtodo: ICAL.Component): number {
	const priority = Number(vtodo.getFirstPropertyValue("priority"));
	return Number.isInteger(priority) && priority >= 0 && priority <= 9 ? priority : 0;
}

/** X-APPLE-SORT-ORDER of [vtodo], or null if it is missing or not an integer */
function parseSortOrder(vtodo: ICAL.Component): number | null {
	const value = vtodo.getFirstPropertyValue("x-apple-sort-order");
	const sortOrder = value === null || String(value).trim() === "" ? NaN : Number(value);
	return Number.isSafeInteger(sortOrder) ? sortOrder : null;
}

/** Values of all CATEGORIES properties of [vtodo], trimmed and without empty or duplicate values */
function parseCategories(vtodo: ICAL.Component): string[] {
	const tags = vtodo.getAllProperties("categories")
		.flatMap(property => property.getValues() as unknown[])
		.map(value => String(value).trim())
		.filter(value => value.length > 0);
	return [...new Set(tags)];
}

/**
 * Creates or updates the task [syncIdHash] in the project [projectIdHash] with the values of [task].
 * Values that CalDav does not know are kept from [existing] (the stored payload of the task, if it exists).
 * Values that the CalDav client may not support are kept as well if the ics does not have them:
 * - The sort order (new tasks are sorted after the existing ones, see {@link newTaskSortOrder})
 * - The reminder, if the ics has reminders that cannot be converted (see {@link parseReminder})
 * - The complete date of a task that is still done (a task that became done without COMPLETED is completed now)
 */
export function collectTaskChanges(syncIdHash: string, projectIdHash: string, isTeam: boolean, task: ParsedTask, existing?: TaskPayload): SyncChanges {
	const now = Date.now();
	const existingCompleteDate = existing?.isDone ? existing.completeDate : null;
	const payload: TaskPayload & { id: number; isTeam: boolean } = {
		...existing,
		// The client needs an id, but replaces it with its own
		id: 0,
		syncIdHash,
		lastChange: now,
		projectId: projectIdHash,
		isTeam,
		...task,
		completeDate: task.isDone ? task.completeDate ?? existingCompleteDate ?? now : null,
		sortOrder: task.sortOrder ?? existing?.sortOrder ?? newTaskSortOrder(now),
		reminderDate: task.reminderDate === undefined ? existing?.reminderDate ?? null : task.reminderDate,
	};
	return { updates: { [TASK_TABLE]: [payload] } };
}

/** Deletes the task [syncIdHash] */
export function collectTaskDeletion(syncIdHash: string): SyncChanges {
	return { deletions: [{ syncIdHash, table: TASK_TABLE, deleteDate: Date.now() }] };
}
