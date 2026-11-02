import { Generated, Insertable } from "kysely";
import { DataType, ForeignKey, TableClass } from "sqlmorpheus";
import { SessionTable } from "./Session";

/**
 * How far a CalDAV session has synced a calendar (with sync-collection reports).
 * Tombstones of a calendar are kept until all sessions that synced it are past them.
 */
export interface CalDavSyncState {
	calDavSyncStateId: Generated<number>;
	sessionId: number;
	// syncIdHash of the project of the calendar
	calendarId: string;
	lastSync: number;
}

@TableClass("CalDavSyncState", "calDavSyncStateId")
export class CalDavSyncStateTable implements Insertable<CalDavSyncState> {
	calDavSyncStateId: number = 0;
	@ForeignKey(SessionTable, "sessionId", { onDelete: "CASCADE" })
	sessionId: number = 0;
	calendarId: string = "";
	@DataType("dateTime")
	lastSync: number = 0;
}
