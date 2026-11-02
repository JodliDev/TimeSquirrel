import { DateTime } from "luxon";

export const RECURRENCE_NONE = "none";
export const RECURRENCE_DAILY = "daily";
export const RECURRENCE_WEEKLY = "weekly";

/**
 * Timeblocks have no time zone. Their wall clock times are calculated as if they were in UTC and written as floating times,
 * so calendar apps display them in their local time (like the client does)
 */
export const CALENDAR_ZONE = "UTC";

/**
 * Payload of a `timeblocks` SyncEntry (see `client/lib/database/tables.dart`).
 * Days (`YYYY-MM-DD`) and times (`HH:mm`) are wall clock values without a time zone. `lastChange` is a unix timestamp in milliseconds.
 */
export interface TimeblockPayload {
	// Local id of the device that created the entry. The client requires it, but ignores its value
	id?: number;
	syncIdHash: string;
	lastChange: number;
	description?: string | null;
	date: string;
	startTime: string;
	endTime: string;
	recurrence: string;
	endRecurrence?: string | null;
	// syncIdHash of the project
	projectId: string;
	overrideFor?: string | null;
	overrideDeletion?: boolean | null;
}

/**
 * Overrides of a timeblock, grouped by the occurrence they replace (see {@link groupOverrides})
 */
export interface OverrideGroups {
	// True when the timeblock is a recurring event, so overrides can become exceptions (RECURRENCE-ID or EXDATE) of it
	isSeries: boolean;
	// Returns true if the timeblock occurs [day] days after its first occurrence
	isOccurrence: (day: number) => boolean;
	// Overrides keyed by the number of days since the first occurrence. Only the first override of each occurrence is used.
	// The client creates one override per occurrence, further ones can only come from devices that changed it at the same time
	byOccurrence: Map<number, TimeblockPayload[]>;
}

export interface EventTimes {
	start: DateTime;
	end: DateTime;
}

/**
 * Groups the [overrides] of [timeblock] by the occurrence they replace. Overrides that do not replace an occurrence are left out.
 * Like in the client, a changed occurrence wins over a deleted one. Otherwise the newest override wins.
 */
export function groupOverrides(timeblock: TimeblockPayload, overrides: TimeblockPayload[]): OverrideGroups {
	// Occurrences are identified by the number of days since the first occurrence
	const lastDay = timeblock.endRecurrence != null ? daysBetween(timeblock.date, timeblock.endRecurrence) : null;
	const recurrence = timeblock.recurrence.toLowerCase();
	const isRecurring = recurrence === RECURRENCE_DAILY || recurrence === RECURRENCE_WEEKLY;
	const isOccurrence = (day: number) => {
		if(!isRecurring) {
			return day === 0;
		}
		return day >= 0
			&& (lastDay == null || day <= lastDay)
			&& (recurrence === RECURRENCE_DAILY || day % 7 === 0);
	};

	const byOccurrence = new Map<number, TimeblockPayload[]>();
	const sorted = [...overrides].sort((a, b) => Number(!!a.overrideDeletion) - Number(!!b.overrideDeletion) || b.lastChange - a.lastChange);
	for(const entry of sorted) {
		const day = daysBetween(timeblock.date, entry.date);
		if(isOccurrence(day)) {
			byOccurrence.set(day, [...byOccurrence.get(day) ?? [], entry]);
		}
	}
	return { isSeries: isRecurring && isOccurrence(0), isOccurrence, byOccurrence };
}

/**
 * Returns the number of calendar days between [from] and [to] (DateTimes or `date` values of timeblocks)
 */
export function daysBetween(from: DateTime | string, to: DateTime | string): number {
	return Math.round(toDay(to).diff(toDay(from), "days").days);
}

function toDay(date: DateTime | string): DateTime {
	return typeof date === "string" ? DateTime.fromISO(date, { zone: CALENDAR_ZONE }) : date.startOf("day");
}

/**
 * Formats [date] as `date` value of a timeblock (`YYYY-MM-DD`)
 */
export function toDateValue(date: DateTime): string {
	return date.toFormat("yyyy-MM-dd");
}

/**
 * Formats [date] as time value of a timeblock (`HH:mm`)
 */
export function toTimeValue(date: DateTime): string {
	return date.toFormat("HH:mm");
}

/**
 * Returns start and end of the occurrence of [entry] that is [day] days after its first occurrence (in {@link CALENDAR_ZONE})
 */
export function getEventTimes(entry: Pick<TimeblockPayload, "date" | "startTime" | "endTime">, day: number): EventTimes {
	const start = DateTime.fromISO(`${entry.date}T${entry.startTime}`, { zone: CALENDAR_ZONE }).plus({ days: day });
	let end = DateTime.fromISO(`${entry.date}T${entry.endTime}`, { zone: CALENDAR_ZONE }).plus({ days: day });
	if(end <= start) {
		end = end.plus({ days: 1 });
	}
	return { start, end };
}
