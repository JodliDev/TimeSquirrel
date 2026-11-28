import { Generated, Insertable } from "kysely";
import { DataType, ForeignKey, Index, TableClass } from "sqlmorpheus";
import { UserTable } from "./User";

export interface SyncEntry {
	syncId: Generated<number>;
	syncIdHash: string;
	userId: number;
	tableName: string;
	syncDate: number;
	lastChange: number;
	payload: string;
	/** syncIdHash of the project (only set for entries that belong to a project) */
	projectIdHash: string | null;
	/** syncIdHash of the recurring timeblock this timeblock overrides */
	overrideFor: string | null;
	/** Generated ics (see caldav/timeblock-ics.ts and caldav/task-ics.ts). Only set for entries that are their own CalDav object */
	ics: string | null;
}

@Index(["userId", "tableName", "projectIdHash"])
@Index(["userId", "overrideFor"])
@Index(["userId", "syncIdHash"])
@Index(["userId", "syncDate"])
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
	projectIdHash: string | null = null;
	@DataType("string")
	overrideFor: string | null = null;
	@DataType("text")
	ics: string | null = null;
}
