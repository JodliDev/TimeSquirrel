import ICAL from "ical.js";
import { SyncChanges, TASK_TABLE } from "../services/sync.service";
import { createVCalendar, definedZone, formatDate, getOnlyComponents, parseVCalendar, unsupported, vCalendarToString, wallClock } from "./ics";

const STATUS_COMPLETED = "COMPLETED";
const STATUS_NEEDS_ACTION = "NEEDS-ACTION";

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
	/** Priority as in CalDav: 0 is undefined, 1 the highest and 9 the lowest. Synced as PRIORITY */
	priority?: number | null;
	/** Tags of the task. Synced as CATEGORIES */
	tags?: string[] | null;
	/** syncIdHash of the project */
	projectId: string;
}

/** Task values that can be read from an ics */
export type ParsedTask = Required<Pick<TaskPayload, "title" | "description" | "isDone" | "completeDate" | "beginDate" | "priority">> & { tags: string[] };

/** Generates the ics of the CalDav vtodo of [task] (see {@link parseTaskIcs} for the opposite direction) */
export function generateTaskIcs(task: TaskPayload): string {
	const vcalendar = createVCalendar();
	const vtodo = new ICAL.Component("vtodo");
	const lastChange = ICAL.Time.fromJSDate(new Date(task.lastChange || 0), true);

	vtodo.addPropertyWithValue("uid", task.syncIdHash);
	vtodo.addPropertyWithValue("dtstamp", lastChange);
	vtodo.addPropertyWithValue("summary", task.title ?? "");
	if(task.description) {
		vtodo.addPropertyWithValue("description", task.description);
	}
	if(task.beginDate) {
		vtodo.addPropertyWithValue("dtstart", ICAL.Time.fromDateString(task.beginDate));
	}
	if(task.priority) {
		vtodo.addPropertyWithValue("priority", task.priority);
	}
	if(task.tags?.length) {
		const categories = new ICAL.Property("categories", vtodo);
		categories.setValues(task.tags);
		vtodo.addProperty(categories);
	}
	vtodo.addPropertyWithValue("status", task.isDone ? STATUS_COMPLETED : STATUS_NEEDS_ACTION);
	if(task.isDone) {
		// Tasks that were done before the complete date was stored do not have one, so the last change is the best approximation
		const completed = task.completeDate ? ICAL.Time.fromJSDate(new Date(task.completeDate), true) : lastChange;
		vtodo.addPropertyWithValue("completed", completed);
	}
	vcalendar.addSubcomponent(vtodo);
	return vCalendarToString(vcalendar);
}

/**
 * Reads the task values of a CalDav vtodo (see {@link generateTaskIcs} for the opposite direction).
 * Properties that tasks cannot store (like DUE) are ignored.
 * A PRIORITY that is not a number from 0 to 9 is read as 0 (undefined).
 * Tasks only store the day of DTSTART, so the time of a DATE-TIME DTSTART is dropped.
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
	const completed = vtodo.getFirstPropertyValue("completed") as ICAL.Time | null;
	const isDone = status === STATUS_COMPLETED || (status === undefined && completed !== null);
	return {
		title: (vtodo.getFirstPropertyValue("summary") as string | null) ?? "",
		description: (vtodo.getFirstPropertyValue("description") as string | null) ?? "",
		isDone,
		completeDate: isDone && completed ? completed.toJSDate().getTime() : null,
		beginDate: start ? formatDate(wallClock(start, definedZone(start))) : null,
		priority: parsePriority(vtodo),
		tags: parseCategories(vtodo),
	};
}

/** PRIORITY of [vtodo], or 0 (undefined) if it is missing or invalid */
function parsePriority(vtodo: ICAL.Component): number {
	const priority = Number(vtodo.getFirstPropertyValue("priority"));
	return Number.isInteger(priority) && priority >= 0 && priority <= 9 ? priority : 0;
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
 * A done task without a complete date (the CalDav client sent no COMPLETED) is completed now.
 */
export function collectTaskChanges(syncIdHash: string, projectIdHash: string, isTeam: boolean, task: ParsedTask): SyncChanges {
	const now = Date.now();
	const payload: TaskPayload & { id: number; isTeam: boolean } = {
		// The client needs an id, but replaces it with its own
		id: 0,
		syncIdHash,
		lastChange: now,
		projectId: projectIdHash,
		isTeam,
		...task,
		completeDate: task.isDone ? task.completeDate ?? now : null,
	};
	return { updates: { [TASK_TABLE]: [payload] } };
}

/** Deletes the task [syncIdHash] */
export function collectTaskDeletion(syncIdHash: string): SyncChanges {
	return { deletions: [{ syncIdHash, table: TASK_TABLE, deleteDate: Date.now() }] };
}
