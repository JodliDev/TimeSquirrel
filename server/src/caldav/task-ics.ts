import ICAL from "ical.js";
import type { SyncChanges } from "../sync.service";
import { createVCalendar, getOnlyComponents, parseVCalendar, unsupported, vCalendarToString } from "./ics";

export const TASK_TABLE = "tasks";
const STATUS_COMPLETED = "COMPLETED";
const STATUS_NEEDS_ACTION = "NEEDS-ACTION";

/** Payload of a task as sent by the client (see `client/lib/database/tables.dart`) */
export interface TaskPayload {
	syncIdHash: string;
	lastChange: number;
	title: string;
	description?: string | null;
	isDone?: boolean | null;
	/** syncIdHash of the project */
	projectId: string;
}

/** Task values that can be read from an ics */
export type ParsedTask = Required<Pick<TaskPayload, "title" | "description" | "isDone">>;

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
	vtodo.addPropertyWithValue("status", task.isDone ? STATUS_COMPLETED : STATUS_NEEDS_ACTION);
	if(task.isDone) {
		// Tasks do not store when they were completed, so the last change is the best approximation
		vtodo.addPropertyWithValue("completed", lastChange);
	}
	vcalendar.addSubcomponent(vtodo);
	return vCalendarToString(vcalendar);
}

/**
 * Reads the task values of a CalDav vtodo (see {@link generateTaskIcs} for the opposite direction).
 * Properties that tasks cannot store (like DUE or PRIORITY) are ignored.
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
	return {
		title: (vtodo.getFirstPropertyValue("summary") as string | null) ?? "",
		description: (vtodo.getFirstPropertyValue("description") as string | null) ?? "",
		isDone: status === STATUS_COMPLETED || (status === undefined && vtodo.hasProperty("completed")),
	};
}

/** Creates or updates the task [syncIdHash] in the project [projectIdHash] with the values of [task] */
export function collectTaskChanges(syncIdHash: string, projectIdHash: string, task: ParsedTask): SyncChanges {
	const payload: TaskPayload & { id: number } = {
		// The client needs an id, but replaces it with its own
		id: 0,
		syncIdHash,
		lastChange: Date.now(),
		projectId: projectIdHash,
		...task,
	};
	return { updates: { [TASK_TABLE]: [payload] } };
}

/** Deletes the task [syncIdHash] */
export function collectTaskDeletion(syncIdHash: string): SyncChanges {
	return { deletions: [{ syncIdHash, table: TASK_TABLE, deleteDate: Date.now() }] };
}
