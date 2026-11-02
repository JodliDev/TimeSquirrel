import { Generated, Insertable } from "kysely";
import { DataType, ForeignKey, TableClass } from "sqlmorpheus";
import { UserTable } from "./User";

/**
 * One CalDAV calendar object resource, pre-rendered from the timeblock payloads in `SyncEntry`.
 * Every project is a calendar. A resource is identified by its calendar and its name, so a resource that moves to another calendar
 * leaves a tombstone in the old one.
 * Deleted resources are kept as tombstones (`deleted` = true, empty `ics`) so sync-collection reports can return them.
 */
export interface CalDavEntry {
	calDavEntryId: Generated<number>;
	userId: number;
	// syncIdHash of the project of the calendar
	calendarId: string;
	// Resource name and UID of the calendar object, which is the syncIdHash of its timeblock
	// (or of an override that is shown in another calendar than its timeblock)
	syncIdHash: string;
	// syncIdHash of the timeblock the resource was generated from (for overrides the timeblock they belong to)
	groupSyncIdHash: string;
	ics: string;
	deleted: boolean;
	syncDate: number;
	// Range of all occurrences, as if their floating times were in UTC
	rangeStart: number | null;
	// Null means the resource recurs indefinitely
	rangeEnd: number | null;
}

@TableClass("CalDavEntry", "calDavEntryId")
export class CalDavEntryTable implements Insertable<CalDavEntry> {
	calDavEntryId: number = 0;
	@ForeignKey(UserTable, "userId", { onDelete: "CASCADE" })
	userId: number = 0;
	calendarId: string = "";
	syncIdHash: string = "";
	groupSyncIdHash: string = "";
	ics: string = "";
	deleted: boolean = false;
	@DataType("dateTime")
	syncDate: number = 0;
	@DataType("dateTime")
	rangeStart: number | null = null;
	@DataType("dateTime")
	rangeEnd: number | null = null;
}
