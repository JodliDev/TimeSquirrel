import { Generated, Insertable } from "kysely";
import { DataType, ForeignKey, TableClass } from "sqlmorpheus";
import { UserTable } from "./User";

export interface SyncEntry {
	syncId: Generated<number>;
	syncIdHash: string;
	userId: number;
	tableName: string;
	syncDate: number;
	lastChange: number;
	payload: string;
	// Only for timeblocks: The VEVENT of this entry alone (see `buildTimeblockEvent()`)
	ics: string | null;
	// Only for timeblocks: The syncIdHash of its project (the CalDAV calendar of the timeblock)
	projectIdHash: string | null;
	// Only for timeblocks: The syncIdHash of the recurring timeblock this timeblock overrides
	overrideFor: string | null;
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
	@DataType("text")
	ics: string | null = null;
	@DataType("string")
	projectIdHash: string | null = null;
	@DataType("string")
	overrideFor: string | null = null;
}
