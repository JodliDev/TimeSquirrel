import { Generated, Insertable } from "kysely";
import { DataType, ForeignKey, TableClass } from "sqlmorpheus";
import { UserTable } from "./User";

/**
 * One CalDAV calendar object resource, pre-rendered from the timeblock payloads in `SyncEntry`.
 * Deleted resources are kept as tombstones (`deleted` = true, empty `ics`) so sync-collection reports can return them.
 */
export interface CalDavEntry {
	calDavEntryId: Generated<number>;
	userId: number;
	// Resource name and UID of the calendar object
	syncIdHash: string;
	// syncIdHash of the timeblock this resource was generated from (the overridden timeblock for overrides)
	groupSyncIdHash: string;
	ics: string;
	deleted: boolean;
	syncDate: number;
	rangeStart: number | null;
	// Null means the resource recurs indefinitely
	rangeEnd: number | null;
	renderVersion: number;
}

@TableClass("CalDavEntry", "calDavEntryId")
export class CalDavEntryTable implements Insertable<CalDavEntry> {
	calDavEntryId: number = 0;
	@ForeignKey(UserTable, "userId", { onDelete: "CASCADE" })
	userId: number = 0;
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
	renderVersion: number = 0;
}
