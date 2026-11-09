import { User, UserTable } from "./tables/User";
import { Session, SessionTable } from "./tables/Session";
import { SyncEntry, SyncEntryTable } from "./tables/SyncEntry";
import { Deletion, DeletionTable } from "./tables/Deletion";
import { DatabaseInstructions } from "sqlmorpheus";

export interface KyselyDatabase {
	User: User;
	Session: Session;
	SyncEntry: SyncEntry;
	Deletion: Deletion;
}

export const SqlMorpheusInstructions: DatabaseInstructions = {
	dialect: "Sqlite",
	version: 5,
	tables: [UserTable, SessionTable, SyncEntryTable, DeletionTable],
	preMigration: (migrations) => {
		migrations.allowMigration(3, "SyncEntry", "recreateTable");
		migrations.allowMigration(4, "SyncEntry", "dropColumn", "lastSync");
	}
};