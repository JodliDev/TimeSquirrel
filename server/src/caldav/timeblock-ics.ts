import ICAL from "ical.js";
import { Kysely, Transaction } from "kysely";
import { KyselyDatabase } from "../database/definitions";

export const TIMEBLOCK_TABLE = "timeblocks";
const RECURRENCE_NONE = "none";
const RRULE_FREQUENCIES: Record<string, string> = {
	daily: "DAILY",
	weekly: "WEEKLY",
};

const MINUTES_PER_DAY = 24 * 60;
/** Maximum number of occurrences that are iterated to find the last day of a recurring event with COUNT or UNTIL */
const MAX_OCCURRENCES = 100000;
const ICAL_WEEKDAYS = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"];
/** RRULE parts that do not change the occurrences of a timeblock (BYDAY is checked separately) */
const IGNORED_RRULE_PARTS = new Set(["WKST"]);

/** Error with the HTTP status that should be sent to the CalDav client */
export class CalDavError extends Error {
	readonly status: number;

	constructor(status: number, message: string) {
		super(message);
		this.status = status;
	}
}

/** Timeblock values that can be read from an ics */
export interface ParsedTimeblock {
	description: string;
	date: string;
	startTime: string;
	endTime: string;
	recurrence: string;
	endRecurrence: string | null;
	exceptionDates: string[];
}

export interface ParsedOverride {
	/** `YYYY-MM-DD`, the day of the occurrence (RECURRENCE-ID) this override replaces */
	recurrenceDate: string;
	timeblock: ParsedTimeblock;
}

export interface ParsedEvent {
	main: ParsedTimeblock;
	/**
	 * Occurrences that were changed on the same day ([ParsedOverride.timeblock] has [ParsedOverride.recurrenceDate] as date).
	 * They are not part of the exceptionDates of [main].
	 */
	overrides: ParsedOverride[];
	/**
	 * Occurrences that were moved to another day. A timeblock override can only replace the occurrence on its own day,
	 * so these are separate timeblocks and their recurrenceDate is part of the exceptionDates of [main].
	 */
	movedOccurrences: ParsedOverride[];
}

/** Payload of a timeblock as sent by the client (see `client/lib/database/tables.dart`) */
export interface TimeblockPayload {
	syncIdHash: string;
	lastChange: number;
	description?: string | null;
	/** `YYYY-MM-DD` */
	date: string;
	/** `HH:mm` */
	startTime: string;
	/** `HH:mm` */
	endTime: string;
	/** `none`, `daily` or `weekly` */
	recurrence: string;
	/** `YYYY-MM-DD`, last day (inclusive) a recurring timeblock occurs on */
	endRecurrence?: string | null;
	/** syncIdHash of the project */
	projectId: string;
	overrideFor?: string | null;
	/** `YYYY-MM-DD` */
	exceptionDates?: string[] | null;
}

/**
 * Whether [override] is part of the CalDav event of [main] (as an occurrence with RECURRENCE-ID).
 * Otherwise, it is its own CalDav event (and [main] excludes the day via its exceptionDates).
 */
export function isMergedOverride(main: TimeblockPayload, override: TimeblockPayload): boolean {
	return main.recurrence !== RECURRENCE_NONE && main.projectId === override.projectId;
}

/** Creates a floating (no timezone) time from a `YYYY-MM-DD` date and a `HH:mm` time */
function floatingTime(date: string, time: string): ICAL.Time {
	return ICAL.Time.fromDateTimeString(`${date}T${time}:00`);
}

function createVEvent(uid: string, timeblock: TimeblockPayload): ICAL.Component {
	const vevent = new ICAL.Component("vevent");
	const start = floatingTime(timeblock.date, timeblock.startTime);
	const end = floatingTime(timeblock.date, timeblock.endTime);
	if(end.compare(start) <= 0) {
		end.adjust(1, 0, 0, 0);
	}

	vevent.addPropertyWithValue("uid", uid);
	vevent.addPropertyWithValue("dtstamp", ICAL.Time.fromJSDate(new Date(timeblock.lastChange || 0), true));
	vevent.addPropertyWithValue("dtstart", start);
	vevent.addPropertyWithValue("dtend", end);
	if(timeblock.description) {
		vevent.addPropertyWithValue("summary", timeblock.description);
	}
	return vevent;
}

export function createVCalendar(): ICAL.Component {
	const vcalendar = new ICAL.Component("vcalendar");
	vcalendar.addPropertyWithValue("version", "2.0");
	vcalendar.addPropertyWithValue("prodid", "-//TimeSquirrel//CalDav//EN");
	return vcalendar;
}

export function vCalendarToString(vcalendar: ICAL.Component): string {
	return `${vcalendar.toString()}\r\n`;
}

/**
 * Generates the ics of the CalDav event of [main].
 * If [main] is recurring, all [overrides] that are part of its event (see {@link isMergedOverride}) are included.
 */
export function generateTimeblockIcs(main: TimeblockPayload, overrides: TimeblockPayload[] = []): string {
	const vcalendar = createVCalendar();
	const vevent = createVEvent(main.syncIdHash, main);
	vcalendar.addSubcomponent(vevent);

	const frequency = RRULE_FREQUENCIES[main.recurrence];
	if(!frequency) {
		return vCalendarToString(vcalendar);
	}

	// UNTIL needs to be floating as well, because DTSTART is floating
	const until = main.endRecurrence ? ICAL.Time.fromDateTimeString(`${main.endRecurrence}T23:59:59`) : undefined;
	vevent.addPropertyWithValue("rrule", ICAL.Recur.fromData({ freq: frequency, until }));

	const mergedOverrides = overrides.filter(override => isMergedOverride(main, override));
	const overrideDates = new Set(mergedOverrides.map(override => override.date));

	for(const date of main.exceptionDates ?? []) {
		if(!overrideDates.has(date)) {
			vevent.addPropertyWithValue("exdate", floatingTime(date, main.startTime));
		}
	}

	for(const override of mergedOverrides) {
		const overrideEvent = createVEvent(main.syncIdHash, override);
		overrideEvent.addPropertyWithValue("recurrence-id", floatingTime(override.date, main.startTime));
		vcalendar.addSubcomponent(overrideEvent);
	}

	return vCalendarToString(vcalendar);
}

/**
 * Regenerates the stored ics of the timeblocks with the syncIdHashes [rootHashes] and all their overrides.
 * Only entries that are their own CalDav event keep an ics, all others (merged overrides and overrides without
 * an existing main entry) are set to null. Every entry whose ics was changed gets [now] as syncDate.
 */
export async function regenerateTimeblockIcs(
	db: Kysely<KyselyDatabase> | Transaction<KyselyDatabase>,
	userId: number,
	rootHashes: Iterable<string>,
	now: number
): Promise<void> {
	for(const rootHash of rootHashes) {
		const rows = await db
			.selectFrom("SyncEntry")
			.select(["syncIdHash", "payload", "ics"])
			.where("userId", "=", userId)
			.where("tableName", "=", TIMEBLOCK_TABLE)
			.where(eb => eb.or([
				eb("syncIdHash", "=", rootHash),
				eb("overrideFor", "=", rootHash),
			]))
			.execute();

		const mainRow = rows.find(row => row.syncIdHash === rootHash);
		const main = mainRow ? JSON.parse(mainRow.payload) as TimeblockPayload : undefined;
		const overrideRows = rows
			.filter(row => row !== mainRow)
			.map(row => ({ row, payload: JSON.parse(row.payload) as TimeblockPayload }));

		const updates = overrideRows.map(({ row, payload }) => ({
			row,
			ics: main && !isMergedOverride(main, payload) ? generateTimeblockIcs(payload) : null,
		}));
		if(mainRow && main) {
			updates.push({ row: mainRow, ics: generateTimeblockIcs(main, overrideRows.map(({ payload }) => payload)) });
		}

		for(const { row, ics } of updates) {
			if(row.ics === ics) {
				continue;
			}
			await db
				.updateTable("SyncEntry")
				.set({ ics, syncDate: now })
				.where("userId", "=", userId)
				.where("syncIdHash", "=", row.syncIdHash)
				.execute();
		}
	}
}

function unsupported(message: string): CalDavError {
	return new CalDavError(403, message);
}

function twoDigits(value: number): string {
	return value.toString().padStart(2, "0");
}

function formatDate(time: ICAL.Time): string {
	return `${time.year.toString().padStart(4, "0")}-${twoDigits(time.month)}-${twoDigits(time.day)}`;
}

function formatTime(time: ICAL.Time): string {
	return `${twoDigits(time.hour)}:${twoDigits(time.minute)}`;
}

function toMinutes(time: ICAL.Time): number {
	return Date.UTC(time.year, time.month - 1, time.day, time.hour, time.minute) / 60000;
}

function weekday(time: ICAL.Time): string {
	return ICAL_WEEKDAYS[new Date(Date.UTC(time.year, time.month - 1, time.day)).getUTCDay()];
}

/** The timezone of [time] if it is a real timezone (defined by a VTIMEZONE of the ics) */
function definedZone(time: ICAL.Time): ICAL.Timezone | null {
	const zone = time.zone;
	return zone instanceof ICAL.Timezone && zone !== ICAL.Timezone.utcTimezone && zone !== ICAL.Timezone.localTimezone
		? zone
		: null;
}

/**
 * Timeblocks use wall clock times without timezone. Times with a TZID (or floating times) are used as they are.
 * UTC times are converted into [zone] (the timezone of the event), or into the timezone of the server if there is none.
 */
function wallClock(time: ICAL.Time, zone: ICAL.Timezone | null): ICAL.Time {
	if(time.zone !== ICAL.Timezone.utcTimezone || time.isDate) {
		return time;
	}
	return zone ? time.convertToZone(zone) : ICAL.Time.fromJSDate(time.toJSDate(), false);
}

function parseTimes(event: ICAL.Event, zone: ICAL.Timezone | null): Pick<ParsedTimeblock, "description" | "date" | "startTime" | "endTime"> {
	if(!event.startDate) {
		throw new CalDavError(400, "DTSTART is missing");
	}
	const start = wallClock(event.startDate, zone);
	const end = wallClock(event.endDate, zone);
	const duration = toMinutes(end) - toMinutes(start);
	if(duration <= 0 || duration > MINUTES_PER_DAY) {
		throw unsupported("Events need to be between one minute and 24 hours long");
	}
	return {
		description: event.summary ?? "",
		date: formatDate(start),
		startTime: formatTime(start),
		endTime: formatTime(end),
	};
}

function parseRecurrence(vevent: ICAL.Component, zone: ICAL.Timezone | null): Pick<ParsedTimeblock, "recurrence" | "endRecurrence"> {
	if(vevent.hasProperty("rdate")) {
		throw unsupported("RDATE is not supported");
	}
	const rrules = vevent.getAllProperties("rrule");
	if(rrules.length === 0) {
		return { recurrence: RECURRENCE_NONE, endRecurrence: null };
	}
	if(rrules.length > 1) {
		throw unsupported("Only one RRULE is supported");
	}

	const rule = rrules[0].getFirstValue() as ICAL.Recur;
	const start = vevent.getFirstPropertyValue("dtstart") as ICAL.Time;
	const recurrence = Object.keys(RRULE_FREQUENCIES).find(key => RRULE_FREQUENCIES[key] === rule.freq);
	if(!recurrence || (rule.interval ?? 1) !== 1) {
		throw unsupported("Only daily and weekly recurrences are supported");
	}
	for(const [part, values] of Object.entries(rule.parts ?? {})) {
		const isStartWeekday = part === "BYDAY" && rule.freq === "WEEKLY" && values.length === 1 && values[0] === weekday(wallClock(start, zone));
		if(!isStartWeekday && !IGNORED_RRULE_PARTS.has(part)) {
			throw unsupported(`${part} is not supported in RRULE`);
		}
	}
	if(!rule.isFinite()) {
		return { recurrence, endRecurrence: null };
	}

	// The last occurrence is used as endRecurrence (which also handles COUNT and UNTIL in a different timezone)
	const iterator = rule.iterator(start);
	let last = start;
	for(let i = 0; i < MAX_OCCURRENCES; i++) {
		const next = iterator.next();
		if(!next) {
			return { recurrence, endRecurrence: formatDate(wallClock(last, zone)) };
		}
		// The iterator reuses the returned object
		last = next.clone();
	}
	throw unsupported("Too many occurrences");
}

/**
 * Reads the timeblock values of a CalDav event (see {@link generateTimeblockIcs} for the opposite direction).
 * Throws a {@link CalDavError} if the ics is invalid or uses features timeblocks do not support.
 */
export function parseTimeblockIcs(ics: string): ParsedEvent {
	let vcalendar: ICAL.Component;
	try {
		vcalendar = new ICAL.Component(ICAL.parse(ics));
	} catch {
		throw new CalDavError(400, "Invalid iCalendar data");
	}
	if(vcalendar.name !== "vcalendar") {
		throw new CalDavError(400, "VCALENDAR is missing");
	}
	if(vcalendar.getAllSubcomponents().some(component => component.name !== "vevent" && component.name !== "vtimezone")) {
		throw unsupported("Only VEVENT is supported");
	}

	const vevents = vcalendar.getAllSubcomponents("vevent");
	const masters = vevents.filter(vevent => !vevent.hasProperty("recurrence-id"));
	if(masters.length !== 1) {
		throw unsupported("Exactly one VEVENT without RECURRENCE-ID is required");
	}

	const master = new ICAL.Event(masters[0]);
	const zone = master.startDate ? definedZone(master.startDate) : null;
	const main: ParsedTimeblock = {
		...parseTimes(master, zone),
		...parseRecurrence(masters[0], zone),
		exceptionDates: [],
	};
	const exceptionDates = new Set(masters[0].getAllProperties("exdate")
		.flatMap(property => property.getValues() as ICAL.Time[])
		.map(time => formatDate(wallClock(time, zone))));

	const overrides: ParsedOverride[] = [];
	const movedOccurrences: ParsedOverride[] = [];
	for(const vevent of vevents.filter(vevent => vevent.hasProperty("recurrence-id"))) {
		if(main.recurrence === RECURRENCE_NONE) {
			throw new CalDavError(400, "RECURRENCE-ID is only allowed for recurring events");
		}
		const recurrenceIdProperty = vevent.getFirstProperty("recurrence-id")!;
		if(recurrenceIdProperty.getParameter("range")) {
			throw unsupported("RANGE is not supported in RECURRENCE-ID");
		}
		if(vevent.hasProperty("rrule") || vevent.hasProperty("rdate")) {
			throw unsupported("Changed occurrences cannot recur");
		}

		const recurrenceDate = formatDate(wallClock(recurrenceIdProperty.getFirstValue() as ICAL.Time, zone));
		if((vevent.getFirstPropertyValue("status") as string | null)?.toUpperCase() === "CANCELLED") {
			exceptionDates.add(recurrenceDate);
			continue;
		}

		const timeblock: ParsedTimeblock = {
			...parseTimes(new ICAL.Event(vevent), zone),
			recurrence: RECURRENCE_NONE,
			endRecurrence: null,
			exceptionDates: [],
		};
		if(timeblock.date === recurrenceDate) {
			overrides.push({ recurrenceDate, timeblock });
		} else {
			movedOccurrences.push({ recurrenceDate, timeblock });
			exceptionDates.add(recurrenceDate);
		}
	}

	for(const override of overrides) {
		exceptionDates.delete(override.recurrenceDate);
	}
	main.exceptionDates = [...exceptionDates].sort();
	return { main, overrides, movedOccurrences };
}
