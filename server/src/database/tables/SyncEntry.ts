import { Insertable } from "kysely";
import { DataType, ForeignKey, TableClass } from "sqlmorpheus";
import { UserTable } from "./User";

export interface SyncEntry {
	syncId: string;
	userId: number;
	tableName: string;
	lastSync: number;
	lastChange: number;
	payload: string;
}

@TableClass("SyncEntry", "syncId")
export class SyncEntryTable implements Insertable<SyncEntry> {
	syncId: string = "";
	@ForeignKey(UserTable, "userId")
	userId: number = 0;
	tableName: string = "";
	@DataType("dateTime")
	lastSync: number = 0;
	@DataType("dateTime")
	lastChange: number = 0;
	payload: string = "";
}
