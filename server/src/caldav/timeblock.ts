import { SyncPayload } from "../sync.service";

export const TIMEBLOCKS_TABLE = "timeblocks";
export const PROJECTS_TABLE = "projects";

export const RECURRENCE_NONE = "none";
export const RECURRENCE_DAILY = "daily";
export const RECURRENCE_WEEKLY = "weekly";

/**
 * Payload of a `timeblocks` SyncEntry (see `Timeblocks` in `client/lib/database/tables.dart`)
 */
export interface TimeblockPayload extends SyncPayload {
	description?: string | null;
	// YYYY-MM-DD
	date: string;
	// HH:mm (wall clock time)
	startTime: string;
	endTime: string;
	// See RECURRENCE_*
	recurrence: string;
	// YYYY-MM-DD, last day (inclusive) of a recurring timeblock. Null means it recurs indefinitely
	endRecurrence?: string | null;
	// syncIdHash of the project
	projectId: string;
	// syncIdHash of the recurring timeblock this timeblock overrides on its date
	overrideFor?: string | null;
	// YYYY-MM-DD, days on which a recurring timeblock does not occur
	exceptionDates?: string[] | null;
}

/**
 * Payload of a `projects` SyncEntry (see `Projects` in `client/lib/database/tables.dart`)
 */
export interface ProjectPayload extends SyncPayload {
	name: string;
	// ARGB value
	color: number;
}

export function isRecurring(timeblock: TimeblockPayload): boolean {
	const recurrence = timeblock.recurrence?.toLowerCase();
	return recurrence === RECURRENCE_DAILY || recurrence === RECURRENCE_WEEKLY;
}

/**
 * Returns true if the recurring (or single) [timeblock] has an occurrence on [day] (YYYY-MM-DD), ignoring its exceptionDates.
 * This mirrors `generateOccurrencesForRange()` in the client.
 */
export function isOccurrence(timeblock: TimeblockPayload, day: string): boolean {
	if(!isRecurring(timeblock)) {
		return day === timeblock.date;
	}
	if(day < timeblock.date || (timeblock.endRecurrence && day > timeblock.endRecurrence)) {
		return false;
	}
	return timeblock.recurrence.toLowerCase() === RECURRENCE_DAILY || weekday(day) === weekday(timeblock.date);
}

function weekday(day: string): number {
	const [year, month, date] = day.split("-").map(Number);
	return new Date(Date.UTC(year, month - 1, date)).getUTCDay();
}

/**
 * Returns [day] (YYYY-MM-DD) moved by [days] days
 */
export function addDays(day: string, days: number): string {
	const [year, month, date] = day.split("-").map(Number);
	return new Date(Date.UTC(year, month - 1, date + days)).toISOString().substring(0, 10);
}

/**
 * Returns [date] (in UTC) as YYYY-MM-DD
 */
export function toDay(date: Date): string {
	return date.toISOString().substring(0, 10);
}

/**
 * Returns the ARGB [color] as `#RRGGBB` (the format of the calendar-color property)
 */
export function toHexColor(color: number): string {
	return "#" + (color & 0xFFFFFF).toString(16).padStart(6, "0").toUpperCase();
}
