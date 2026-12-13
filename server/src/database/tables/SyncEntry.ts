import { Generated, Insertable } from "kysely";
import { DataType, ForeignKey, Index, TableClass } from "sqlmorpheus";
import { UserTable } from "./User";
import { TeamTable } from "./Team";

export interface SyncEntry {
	syncId: Generated<number>;
	syncIdHash: string;
	/** User that created the entry. Null if the user was deleted (only team entries are kept, see UserService.deleteInactiveUsers) */
	userId: number | null;
	/** Team the entry is shared with (null for personal entries) */
	teamId: number | null;
	tableName: string;
	syncDate: number;
	/** Increases with every change, so clients can request the changes after the last one they received (see SyncService) */
	syncOrderId: number;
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
@Index(["teamId", "tableName", "projectIdHash"])
@Index(["teamId", "overrideFor"])
@Index(["teamId", "syncIdHash"])
@Index(["teamId", "syncDate"])
@Index(["userId", "syncOrderId"])
@Index(["teamId", "syncOrderId"])
@TableClass("SyncEntry", "syncId")
export class SyncEntryTable implements Insertable<SyncEntry> {
	syncId: number = 0;
	syncIdHash: string = "";
	@ForeignKey(UserTable, "userId", { onDelete: "SET NULL" })
	userId: number = 0;
	@ForeignKey(TeamTable, "teamId", { onDelete: "CASCADE" })
	@DataType("number")
	teamId: number | null = null;
	tableName: string = "";
	@DataType("dateTime")
	syncDate: number = 0;
	syncOrderId: number = 0;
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
