import ICAL from "ical.js";
import { Kysely, Transaction } from "kysely";
import { KyselyDatabase } from "../database/definitions";

export const TIMEBLOCK_TABLE = "timeblocks";
const RECURRENCE_NONE = "none";
const RRULE_FREQUENCIES: Record<string, string> = {
	daily: "DAILY",
	weekly: "WEEKLY",
};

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
