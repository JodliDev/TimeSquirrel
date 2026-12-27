import ICAL from "ical.js";
import { Kysely, Transaction } from "kysely";
import { KyselyDatabase } from "../database/definitions";
import {
	CalDavError,
	createVCalendar, definedZone, floatingTime,
	formatDate,
	formatTime,
	getOnlyComponents,
	parseVCalendar, toMinutes,
	unsupported,
	vCalendarToString,
	wallClock, weekday
} from "./ics";
import { TIMEBLOCK_TABLE } from "../services/sync.service";
import { inScope, UserScope } from "../auth/scope";

const RECURRENCE_NONE = "none";
/** Supported recurrences. Timeblocks use the RRULE FREQ values directly */
const RRULE_FREQUENCIES = new Set(["DAILY", "WEEKLY", "MONTHLY"]);

/** iCalendar weekdays in the order they are stored in (see TimeblockPayload.weekdays) */
const WEEKDAYS = ["MO", "TU", "WE", "TH", "FR", "SA", "SU"];

const MINUTES_PER_DAY = 23 * 60 + 59;
/** Maximum number of occurrences that are iterated to find the last day of a recurring event with COUNT or UNTIL */
const MAX_OCCURRENCES = 100000;
/** RRULE parts that do not change the occurrences of a timeblock (BYDAY and BYMONTHDAY are checked separately) */
const IGNORED_RRULE_PARTS = new Set(["WKST"]);

/** Timeblock values that can be read from an ics */
export type ParsedTimeblock = Pick<TimeblockPayload,
	"description" |
	"date" |
	"startTime" |
	"endTime" |
	"recurrence" |
	"weekdays" |
	"endRecurrence" |
	"exceptionDates">;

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
	/** `none`, `DAILY`, `WEEKLY` or `MONTHLY` */
	recurrence: string;
	/**
	 * Days a weekly timeblock occurs on as in BYDAY, e.g. `MO,WE,FR`.
	 * Null (or missing for older clients) if it only occurs on the weekday of [date]
	 */
	weekdays?: string | null;
	/** `YYYY-MM-DD`, last day (inclusive) a recurring timeblock occurs on */
	endRecurrence?: string | null;
	/** syncIdHash of the project */
	projectId: string;
	overrideFor?: string | null;
	/** `YYYY-MM-DD` */
	exceptionDates?: string[] | null;
	/** Whether the client shows a floating notification while the timeblock is active (not part of the ics) */
	hasFloatingNotification?: boolean | null;
}

/**
 * Whether [override] is part of the CalDav event of [main] (as an occurrence with RECURRENCE-ID).
 * Otherwise, it is its own CalDav event (and [main] excludes the day via its exceptionDates).
 */
export function isMergedOverride(main: TimeblockPayload, override: TimeblockPayload): boolean {
	return main.recurrence !== RECURRENCE_NONE && main.projectId === override.projectId;
}

/** The valid [weekdays] in the order of the week, without duplicates */
function sortedWeekdays(weekdays: string[]): string[] {
	return WEEKDAYS.filter(day => weekdays.includes(day));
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

/**
 * Generates the ics of the CalDav event of [main].
 * If [main] is recurring, all [overrides] that are part of its event (see {@link isMergedOverride}) are included.
 */
export function generateTimeblockIcs(main: TimeblockPayload, overrides: TimeblockPayload[] = []): string {
	const vcalendar = createVCalendar();
	const vevent = createVEvent(main.syncIdHash, main);
	vcalendar.addSubcomponent(vevent);

	const frequency = main.recurrence;
	if(!RRULE_FREQUENCIES.has(frequency)) {
		return vCalendarToString(vcalendar);
	}

	// UNTIL needs to be floating as well, because DTSTART is floating
	const until = main.endRecurrence ? ICAL.Time.fromDateTimeString(`${main.endRecurrence}T23:59:59`) : undefined;
	const weekdays = frequency === "WEEKLY" ? sortedWeekdays(main.weekdays?.split(",") ?? []) : [];
	vevent.addPropertyWithValue("rrule", ICAL.Recur.fromData({
		freq: frequency,
		until: until,
		byday: weekdays.length ? weekdays : undefined,
	}));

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
 * Only entries that [scope] can see are considered (overrides of team timeblocks can belong to other members).
 */
export async function regenerateTimeblockIcs(
	db: Kysely<KyselyDatabase> | Transaction<KyselyDatabase>,
	scope: UserScope,
	rootHashes: Iterable<string>,
	now: number
): Promise<void> {
	for(const rootHash of rootHashes) {
		const rows = await db
			.selectFrom("SyncEntry")
			.select(["syncId", "syncIdHash", "payload", "ics"])
			// The ics is shared by all members, so it contains all overrides (readable by [scope] or not)
			.where(inScope(scope))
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
				.where("syncId", "=", row.syncId)
				.execute();
		}
	}
}


function parseTimes(event: ICAL.Event, zone: ICAL.Timezone | null): Pick<ParsedTimeblock, "description" | "date" | "startTime" | "endTime"> {
	if(!event.startDate) {
		throw new CalDavError(400, "DTSTART is missing");
	}
	const start = wallClock(event.startDate, zone);
	const end = wallClock(event.endDate, zone);
	const duration = toMinutes(end) - toMinutes(start);
	if(duration <= 0 || duration > MINUTES_PER_DAY) {
		throw unsupported("Events need to be between one minute less than 24 hours");
	}
	return {
		description: event.summary ?? "",
		date: formatDate(start),
		startTime: formatTime(start),
		endTime: formatTime(end),
	};
}

function parseRecurrence(vevent: ICAL.Component, zone: ICAL.Timezone | null): Pick<ParsedTimeblock, "recurrence" | "weekdays" | "endRecurrence"> {
	if(vevent.hasProperty("rdate")) {
		throw unsupported("RDATE is not supported");
	}
	const rrules = vevent.getAllProperties("rrule");
	if(rrules.length === 0) {
		return { recurrence: RECURRENCE_NONE, weekdays: null, endRecurrence: null };
	}
	if(rrules.length > 1) {
		throw unsupported("Only one RRULE is supported");
	}

	const rule = rrules[0].getFirstValue() as ICAL.Recur;
	const start = vevent.getFirstPropertyValue("dtstart") as ICAL.Time;
	const startDay = weekday(wallClock(start, zone));
	let recurrence: string = rule.freq;
	let weekdays: string | null = null;
	if(!RRULE_FREQUENCIES.has(recurrence) || (rule.interval ?? 1) !== 1) {
		throw unsupported("Only daily, weekly and monthly recurrences are supported");
	}
	for(const [part, values] of Object.entries(rule.parts ?? {})) {
		if(part === "BYDAY" && (rule.freq === "WEEKLY" || rule.freq === "DAILY")) {
			const days = sortedWeekdays(values as string[]);
			// Values like 1MO are not allowed for these frequencies
			if(!days.length || (values as string[]).some(day => !WEEKDAYS.includes(day))) {
				throw unsupported("Invalid BYDAY in RRULE");
			}
			const isStartDay = days.length === 1 && days[0] === startDay;
			// BYDAY is in the timezone of DTSTART, so the days would have to be shifted as well
			if(!isStartDay && weekday(start) !== startDay) {
				throw unsupported("BYDAY is not supported if the day changes with the timezone");
			}
			// A daily event that is limited to some weekdays is the same as a weekly one
			recurrence = "WEEKLY";
			weekdays = days.join(",");
			continue;
		}
		const isStartMonthDay = part === "BYMONTHDAY" && rule.freq === "MONTHLY" && values.length === 1 && values[0] === wallClock(start, zone).day;
		if(!isStartMonthDay && !IGNORED_RRULE_PARTS.has(part)) {
			throw unsupported(`${part} is not supported in RRULE`);
		}
	}
	if(!rule.isFinite()) {
		return { recurrence, weekdays, endRecurrence: null };
	}

	// The last occurrence is used as endRecurrence (which also handles COUNT and UNTIL in a different timezone)
	const iterator = rule.iterator(start);
	let last = start;
	for(let i = 0; i < MAX_OCCURRENCES; i++) {
		const next = iterator.next();
		if(!next) {
			return { recurrence, weekdays, endRecurrence: formatDate(wallClock(last, zone)) };
		}
		// The iterator reuses the returned object
		last = next.clone();
	}
	throw unsupported("Too many occurrences");
}

/**
 * Moves the date of [timeblock] to the first of its weekdays, since timeblocks always occur on their date.
 * A single weekday is the weekday of the date then, so it is not needed anymore (like in the client).
 */
function alignToWeekdays(timeblock: ParsedTimeblock): ParsedTimeblock {
	if(!timeblock.weekdays) {
		return timeblock;
	}
	const weekdays = timeblock.weekdays.split(",");
	const date = ICAL.Time.fromDateString(timeblock.date);
	while(!weekdays.includes(weekday(date))) {
		date.adjust(1, 0, 0, 0);
	}
	return { ...timeblock, date: formatDate(date), weekdays: weekdays.length > 1 ? timeblock.weekdays : null };
}

/**
 * Reads the timeblock values of a CalDav event (see {@link generateTimeblockIcs} for the opposite direction).
 * Throws a {@link CalDavError} if the ics is invalid or uses features timeblocks do not support.
 */
export function parseTimeblockIcs(ics: string | ICAL.Component): ParsedEvent {
	const vcalendar = typeof ics === "string" ? parseVCalendar(ics) : ics;
	const vevents = getOnlyComponents(vcalendar, "vevent");
	
	const masters: ICAL.Component[] = [];
	const overrides: ICAL.Component[] = [];
	for(const vevent of vevents) {
		if(vevent.hasProperty("recurrence-id")) {
			overrides.push(vevent);
		}
		else {
			masters.push(vevent);
		}
	}
	if(masters.length !== 1) {
		throw unsupported("Exactly one VEVENT without RECURRENCE-ID is required");
	}
	
	const master = new ICAL.Event(masters[0]);
	const zone = master.startDate ? definedZone(master.startDate) : null;
	const main = alignToWeekdays({
		...parseTimes(master, zone),
		...parseRecurrence(masters[0], zone),
		exceptionDates: [],
	});
	
	if(overrides.length && main.recurrence === RECURRENCE_NONE) {
		throw new CalDavError(400, "RECURRENCE-ID is only allowed for recurring events");
	}
	
	const exceptionDates = new Set(masters[0].getAllProperties("exdate")
		.flatMap(property => property.getValues() as ICAL.Time[])
		.map(time => formatDate(wallClock(time, zone))));

	const parsedOverrides: ParsedOverride[] = [];
	for(const vevent of overrides) {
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
			weekdays: null,
			endRecurrence: null,
			exceptionDates: [],
		};
		if(timeblock.date != recurrenceDate) {
			throw unsupported("Occurrences cannot be moved to another day");
		}
		parsedOverrides.push({ recurrenceDate, timeblock });
	}

	for(const override of parsedOverrides) {
		exceptionDates.delete(override.recurrenceDate);
	}
	main.exceptionDates = [...exceptionDates].sort();
	return { main, overrides: parsedOverrides };
}
