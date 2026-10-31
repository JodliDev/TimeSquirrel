import { DateTime, IANAZone } from "luxon";
import { tzlib_get_ical_block } from "timezones-ical-library";

/**
 * Bump whenever the generated iCalendar output changes, so existing CalDavEntry rows get regenerated
 */
export const RENDER_VERSION = 1;

const RECURRENCE_DAILY = "daily";
const RECURRENCE_WEEKLY = "weekly";

/**
 * Payload of a `timeblocks` SyncEntry (see `client/lib/database/tables.dart`). Dates are unix timestamps in milliseconds.
 */
export interface TimeblockPayload {
	syncIdHash: string;
	lastChange: number;
	description?: string | null;
	date: number;
	startTime: number;
	endTime: number;
	recurrence: string;
	endRecurrence?: number | null;
	// syncIdHash of the project
	projectId: string;
	overrideFor?: string | null;
	overrideDeletion?: boolean | null;
}

export interface ProjectPayload {
	syncIdHash: string;
	name: string;
}

/**
 * A rendered calendar object resource
 */
export interface CalendarResource {
	syncIdHash: string;
	groupSyncIdHash: string;
	ics: string;
	rangeStart: number;
	rangeEnd: number | null;
	projectSyncIdHashes: string[];
}

interface TimeZoneInfo {
	// Zone used for date calculations
	zone: string;
	// TZID written into the iCalendar data, null for UTC
	tzid: string | null;
	vtimezone: string | null;
}

interface EventTimes {
	start: DateTime;
	end: DateTime;
}

/**
 * Returns true if [timezone] is a time zone that can be used for CalDAV output
 */
export function isValidTimezone(timezone: string): boolean {
	return IANAZone.isValidZone(timezone) && Array.isArray(tzlib_get_ical_block(timezone));
}

function getTimeZoneInfo(timezone: string): TimeZoneInfo {
	if(timezone && isValidTimezone(timezone)) {
		const [vtimezone, tzidLine] = tzlib_get_ical_block(timezone) as string[];
		const tzid = tzidLine.replace(/^TZID=/, "");
		if(tzid !== "Etc/UTC") {
			return { zone: timezone, tzid, vtimezone };
		}
	}
	return { zone: "UTC", tzid: null, vtimezone: null };
}

/**
 * Splits a list of timeblock payloads into calendar object resources.
 * This mirrors how the client displays timeblocks (see `generateOccurrencesForRange()` in the client):
 * - Recurring timeblocks repeat at the same wall clock time in [timezone]
 * - An override replaces the occurrence of the timeblock it overrides on the day of its `date`.
 *   It becomes part of the resource of its timeblock (as RECURRENCE-ID or EXDATE) when it matches an occurrence
 *   and a standalone resource otherwise.
 *
 * @param timeblocks All timeblocks of the requested groups (timeblocks and their overrides)
 * @param projects Projects referenced by [timeblocks], keyed by syncIdHash
 * @param timezone IANA time zone name of the user. Empty means UTC
 */
export function buildCalendarResources(
	timeblocks: TimeblockPayload[],
	projects: Map<string, ProjectPayload>,
	timezone: string,
): CalendarResource[] {
	const tz = getTimeZoneInfo(timezone);
	const mainTimeblocks = new Map<string, TimeblockPayload>();
	const overrides = new Map<string, TimeblockPayload[]>();
	for(const timeblock of timeblocks) {
		if(timeblock.overrideFor) {
			const list = overrides.get(timeblock.overrideFor) ?? [];
			list.push(timeblock);
			overrides.set(timeblock.overrideFor, list);
		}
		else {
			mainTimeblocks.set(timeblock.syncIdHash, timeblock);
		}
	}

	const resources: CalendarResource[] = [];
	const groupSyncIdHashes = new Set([...mainTimeblocks.keys(), ...overrides.keys()]);
	for(const groupSyncIdHash of groupSyncIdHashes) {
		resources.push(...buildGroup(groupSyncIdHash, mainTimeblocks.get(groupSyncIdHash), overrides.get(groupSyncIdHash) ?? [], projects, tz));
	}
	return resources;
}

function buildGroup(
	groupSyncIdHash: string,
	timeblock: TimeblockPayload | undefined,
	overrides: TimeblockPayload[],
	projects: Map<string, ProjectPayload>,
	tz: TimeZoneInfo,
): CalendarResource[] {
	const resources: CalendarResource[] = [];
	const addStandalone = (entry: TimeblockPayload) => {
		const times = getEventTimes(entry, 0, tz);
		resources.push(createResource(entry.syncIdHash, groupSyncIdHash, [createEvent(entry, entry.syncIdHash, times, projects, tz)], [entry], times.start, times.end, tz));
	};

	if(!timeblock) {
		// The client still displays overrides whose timeblock does not exist (anymore)
		overrides.filter(entry => !entry.overrideDeletion).forEach(addStandalone);
		return resources;
	}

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

	// Group overrides by the occurrence they replace
	const overridesByDay = new Map<number, TimeblockPayload[]>();
	for(const entry of overrides) {
		const day = daysBetween(timeblock.date, entry.date);
		if(isOccurrence(day)) {
			const list = overridesByDay.get(day) ?? [];
			list.push(entry);
			overridesByDay.set(day, list);
		}
		else if(!entry.overrideDeletion) {
			addStandalone(entry);
		}
	}

	if(!isRecurring || !isOccurrence(0)) {
		// A single occurrence can not have exceptions in iCalendar, so every override becomes standalone
		const isReplaced = overridesByDay.size > 0 || !isOccurrence(0);
		if(!isReplaced) {
			const times = getEventTimes(timeblock, 0, tz);
			resources.unshift(createResource(timeblock.syncIdHash, groupSyncIdHash, [createEvent(timeblock, timeblock.syncIdHash, times, projects, tz)], [timeblock], times.start, times.end, tz));
		}
		for(const list of overridesByDay.values()) {
			list.filter(entry => !entry.overrideDeletion).forEach(addStandalone);
		}
		return resources;
	}

	const firstTimes = getEventTimes(timeblock, 0, tz);
	const exDates: DateTime[] = [];
	const exceptions: string[][] = [];
	const usedEntries = [timeblock];
	let rangeStart = firstTimes.start;
	let rangeEnd: DateTime | null = lastDay != null ? getEventTimes(timeblock, lastDay, tz).end : null;
	for(const [day, list] of [...overridesByDay].sort(([a], [b]) => a - b)) {
		const recurrenceId = getEventTimes(timeblock, day, tz).start;
		const [replacement, ...others] = list.filter(entry => !entry.overrideDeletion);
		if(!replacement) {
			exDates.push(recurrenceId);
			continue;
		}
		// Only one exception per occurrence is allowed. The client displays all of them, so the rest become standalone
		others.forEach(addStandalone);

		const times = getEventTimes(replacement, 0, tz);
		exceptions.push(createEvent(replacement, timeblock.syncIdHash, times, projects, tz, [formatDateProperty("RECURRENCE-ID", recurrenceId, tz)]));
		usedEntries.push(replacement);
		rangeStart = DateTime.min(rangeStart, times.start);
		rangeEnd = rangeEnd && DateTime.max(rangeEnd, times.end);
	}

	const rrule = `RRULE:FREQ=${recurrence === RECURRENCE_DAILY ? "DAILY" : "WEEKLY"}`
		+ (lastDay != null ? `;UNTIL=${formatUtc(getEventTimes(timeblock, lastDay, tz).start)}` : "");
	const mainEvent = createEvent(timeblock, timeblock.syncIdHash, firstTimes, projects, tz, [
		rrule,
		...exDates.map(date => formatDateProperty("EXDATE", date, tz)),
	]);
	resources.unshift(createResource(timeblock.syncIdHash, groupSyncIdHash, [mainEvent, ...exceptions], usedEntries, rangeStart, rangeEnd, tz));
	return resources;
}

/**
 * Returns the number of days between two `date` values of timeblocks.
 * They are local midnights of the device that created them, so a daylight saving time change in between is rounded away.
 */
function daysBetween(from: number, to: number): number {
	return Math.round((to - from) / (1000 * 60 * 60 * 24));
}

/**
 * Returns start and end of the occurrence of [entry] that is [day] days after its first occurrence.
 * Days are added in the time zone of [tz], so the wall clock time stays the same (like the client does for recurring timeblocks).
 */
function getEventTimes(entry: TimeblockPayload, day: number, tz: TimeZoneInfo): EventTimes {
	const start = DateTime.fromMillis(entry.startTime, { zone: tz.zone }).startOf("minute").plus({ days: day });
	let end = DateTime.fromMillis(entry.endTime, { zone: tz.zone }).startOf("minute").plus({ days: day });
	if(end <= start) {
		end = start.set({ hour: end.hour, minute: end.minute }).plus({ days: 1 });
	}
	return { start, end };
}

function createResource(
	syncIdHash: string,
	groupSyncIdHash: string,
	events: string[][],
	entries: TimeblockPayload[],
	rangeStart: DateTime,
	rangeEnd: DateTime | null,
	tz: TimeZoneInfo,
): CalendarResource {
	const lines = [
		"BEGIN:VCALENDAR",
		"VERSION:2.0",
		"PRODID:-//TimeSquirrel//CalDAV//EN",
		"CALSCALE:GREGORIAN",
		...(tz.vtimezone ? tz.vtimezone.split(/\r?\n/) : []),
		...events.flat(),
		"END:VCALENDAR",
	];
	return {
		syncIdHash,
		groupSyncIdHash,
		ics: lines.map(foldLine).join("\r\n") + "\r\n",
		rangeStart: rangeStart.toMillis(),
		rangeEnd: rangeEnd?.toMillis() ?? null,
		projectSyncIdHashes: [...new Set(entries.map(entry => entry.projectId))],
	};
}

function createEvent(
	entry: TimeblockPayload,
	uid: string,
	times: EventTimes,
	projects: Map<string, ProjectPayload>,
	tz: TimeZoneInfo,
	additionalLines: string[] = [],
): string[] {
	const lastChange = formatUtc(DateTime.fromMillis(entry.lastChange || 0));
	return [
		"BEGIN:VEVENT",
		`UID:${uid}`,
		`DTSTAMP:${lastChange}`,
		`LAST-MODIFIED:${lastChange}`,
		formatDateProperty("DTSTART", times.start, tz),
		formatDateProperty("DTEND", times.end, tz),
		`SUMMARY:${escapeText(getSummary(entry, projects))}`,
		...(projects.has(entry.projectId) ? [`CATEGORIES:${escapeText(projects.get(entry.projectId)!.name)}`] : []),
		...additionalLines,
		"END:VEVENT",
	];
}

function getSummary(entry: TimeblockPayload, projects: Map<string, ProjectPayload>): string {
	return [projects.get(entry.projectId)?.name, entry.description]
		.filter(part => !!part)
		.join(" - ");
}

function formatUtc(date: DateTime): string {
	return date.toUTC().toFormat("yyyyMMdd'T'HHmmss'Z'");
}

function formatDateProperty(name: string, date: DateTime, tz: TimeZoneInfo): string {
	return tz.tzid
		? `${name};TZID=${tz.tzid}:${date.toFormat("yyyyMMdd'T'HHmmss")}`
		: `${name}:${formatUtc(date)}`;
}

function escapeText(text: string): string {
	return text
		.replace(/\\/g, "\\\\")
		.replace(/;/g, "\\;")
		.replace(/,/g, "\\,")
		.replace(/\r?\n/g, "\\n");
}

/**
 * Folds [line] into lines of at most 75 octets (RFC 5545 section 3.1) without splitting multibyte characters
 */
function foldLine(line: string): string {
	if(Buffer.byteLength(line) <= 75) {
		return line;
	}
	const parts: string[] = [];
	let current = "";
	let currentBytes = 0;
	for(const char of line) {
		const charBytes = Buffer.byteLength(char);
		// Continuation lines start with a space, which counts towards the limit
		const limit = parts.length === 0 ? 75 : 74;
		if(currentBytes + charBytes > limit) {
			parts.push(current);
			current = "";
			currentBytes = 0;
		}
		current += char;
		currentBytes += charBytes;
	}
	parts.push(current);
	return parts.join("\r\n ");
}
