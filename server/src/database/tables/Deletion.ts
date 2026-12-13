import { Generated, Insertable } from "kysely";
import { DataType, ForeignKey, Index, TableClass } from "sqlmorpheus";
import { UserTable } from "./User";
import { TeamTable } from "./Team";

export interface Deletion {
	deletionId: Generated<number>;
	/** Null if the user was deleted (only team deletions are kept, see UserService.deleteInactiveUsers) */
	userId: number | null;
	/** Team of the deleted entry (null for personal entries) */
	teamId: number | null;
	syncIdHash: string;
	tableName: string;
	deleteDate: number;
	syncDate: number;
	/** Shares its values with SyncEntry.syncOrderId */
	syncOrderId: number;
	projectIdHash: string | null;
}

@Index(["userId", "syncDate"])
@Index(["teamId", "syncDate"])
@Index(["userId", "syncOrderId"])
@Index(["teamId", "syncOrderId"])
@TableClass("Deletion", "deletionId")
export class DeletionTable implements Insertable<Deletion> {
	deletionId: number = 0;
	@ForeignKey(UserTable, "userId", { onDelete: "SET NULL" })
	userId: number = 0;
	@ForeignKey(TeamTable, "teamId", { onDelete: "CASCADE" })
	@DataType("number")
	teamId: number | null = null;
	syncIdHash: string = "";
	tableName: string = "";
	@DataType("dateTime")
	deleteDate: number = 0;
	@DataType("dateTime")
	syncDate: number = 0;
	syncOrderId: number = 0;
	@DataType("string")
	projectIdHash: string | null = null;
}
