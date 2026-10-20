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
		migrations.allowMigration(3, "SyncEntry", "dropColumn", "lastSync");
		migrations.allowMigration(5, "SyncEntry", "recreateTable");
		migrations.allowMigration(5, "SyncEntry", "dropColumn", "lastSync");
		return {
			up: `CREATE TABLE IF NOT EXISTS "Deletion" (
				"deletionId" INTEGER PRIMARY KEY AUTOINCREMENT,
				"userId" INTEGER,
				"syncIdHash" TEXT,
				"table" TEXT,
				"deleteDate" INTEGER,
				"syncDate" INTEGER,
				FOREIGN KEY ("userId") REFERENCES "User" ("userId")
			);`,
			down: `DROP TABLE IF EXISTS "Deletion";`
		};
	}
};