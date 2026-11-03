import { Generated, Insertable } from "kysely";
import { DataType, ForeignKey, TableClass } from "sqlmorpheus";
import { UserTable } from "./User";

/**
 * A synced entry of a device (its payload). Timeblocks also store their part of the CalDAV calendars (see `CalDavService`).
 */
export interface SyncEntry {
	syncId: Generated<number>;
	syncIdHash: string;
	userId: number;
	tableName: string;
	syncDate: number;
	lastChange: number;
	payload: string;
	// Copied from the payload, null if it has none
	projectId: string | null;
	overrideFor: string | null;
	// VEVENT of the timeblock, null if it is not shown in a calendar (e.g. deletion overrides).
	// A shown timeblock is part of the calendar of its project
	ics: string | null;
	// Name of the calendar object resource the VEVENT is part of (the syncIdHash of the timeblock for exceptions), null if not shown
	calDavResourceId: string | null;
	// Last change of the resource the VEVENT is part of (null if never generated)
	calDavSyncDate: number | null;
	// Range of all occurrences of the VEVENT, as if their floating times were in UTC. A null rangeEnd means it recurs indefinitely
	rangeStart: number | null;
	rangeEnd: number | null;
}

@TableClass("SyncEntry", "syncId")
export class SyncEntryTable implements Insertable<SyncEntry> {
	syncId: number = 0;
	syncIdHash: string = "";
	@ForeignKey(UserTable, "userId")
	userId: number = 0;
	tableName: string = "";
	@DataType("dateTime")
	syncDate: number = 0;
	@DataType("dateTime")
	lastChange: number = 0;
	payload: string = "";
	@DataType("string")
	projectId: string | null = null;
	@DataType("string")
	overrideFor: string | null = null;
	@DataType("text")
	ics: string | null = null;
	@DataType("string")
	calDavResourceId: string | null = null;
	@DataType("dateTime")
	calDavSyncDate: number | null = null;
	@DataType("dateTime")
	rangeStart: number | null = null;
	@DataType("dateTime")
	rangeEnd: number | null = null;
}
