import { Generated, Insertable } from "kysely";
import { DataType, ForeignKey, Index, TableClass } from "sqlmorpheus";
import { UserTable } from "./User";

export interface Deletion {
	deletionId: Generated<number>;
	userId: number;
	syncIdHash: string;
	tableName: string;
	deleteDate: number;
	syncDate: number;
	projectIdHash: string | null;
}

@Index(["userId", "syncDate"])
@TableClass("Deletion", "deletionId")
export class DeletionTable implements Insertable<Deletion> {
	deletionId: number = 0;
	@ForeignKey(UserTable, "userId")
	userId: number = 0;
	syncIdHash: string = "";
	tableName: string = "";
	@DataType("dateTime")
	deleteDate: number = 0;
	@DataType("dateTime")
	syncDate: number = 0;
	@DataType("string")
	projectIdHash: string | null = null;
}
