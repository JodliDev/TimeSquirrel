import { User, UserTable } from "./tables/User";
import { Session, SessionTable } from "./tables/Session";
import { SyncEntry, SyncEntryTable } from "./tables/SyncEntry";
import { Deletion, DeletionTable } from "./tables/Deletion";
import { CalDavEntry, CalDavEntryTable } from "./tables/CalDavEntry";
import { CalDavEntryProject, CalDavEntryProjectTable } from "./tables/CalDavEntryProject";
import { DatabaseInstructions } from "sqlmorpheus";

export interface KyselyDatabase {
	User: User;
	Session: Session;
	SyncEntry: SyncEntry;
	Deletion: Deletion;
	CalDavEntry: CalDavEntry;
	CalDavEntryProject: CalDavEntryProject;
}

export const SqlMorpheusInstructions: DatabaseInstructions = {
	dialect: "Sqlite",
	version: 5,
	tables: [UserTable, SessionTable, SyncEntryTable, DeletionTable, CalDavEntryTable, CalDavEntryProjectTable],
	preMigration: (migrations) => {
		migrations.allowMigration(3, "SyncEntry", "recreateTable");
		migrations.allowMigration(4, "SyncEntry", "dropColumn", "lastSync");
	}
};