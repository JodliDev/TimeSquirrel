import { User, UserTable } from "./tables/User";
import { Session, SessionTable } from "./tables/Session";
import { SyncEntry, SyncEntryTable } from "./tables/SyncEntry";
import { Deletion, DeletionTable } from "./tables/Deletion";
import { JoinRequest, JoinRequestTable } from "./tables/JoinRequest";
import { DatabaseInstructions } from "sqlmorpheus";

export interface KyselyDatabase {
	User: User;
	Session: Session;
	SyncEntry: SyncEntry;
	Deletion: Deletion;
	JoinRequests: JoinRequest;
}

export const SqlMorpheusInstructions: DatabaseInstructions = {
	dialect: "Sqlite",
	version: 13,
	tables: [UserTable, SessionTable, SyncEntryTable, DeletionTable, JoinRequestTable],
	preMigration: (migrations) => {
		migrations.allowMigration(3, "SyncEntry", "recreateTable");
		migrations.allowMigration(4, "SyncEntry", "dropColumn", "lastSync");
		migrations.allowMigration(7, "User", "dropColumn", "password");
		migrations.allowMigration(10, "JoinRequests", "recreateTable");
		migrations.renameColumn(13, "User", "userName", "userToken");
	}
};