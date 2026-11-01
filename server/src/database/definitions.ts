import { User, UserTable } from "./tables/User";
import { Session, SessionTable } from "./tables/Session";
import { SyncEntry, SyncEntryTable } from "./tables/SyncEntry";
import { Deletion, DeletionTable } from "./tables/Deletion";
import { CalDavEntry, CalDavEntryTable } from "./tables/CalDavEntry";
import { CalDavEntryProject, CalDavEntryProjectTable } from "./tables/CalDavEntryProject";
import { CalDavPendingChange, CalDavPendingChangeTable } from "./tables/CalDavPendingChange";
import { Project, ProjectTable } from "./tables/Project";
import { DatabaseInstructions } from "sqlmorpheus";

export interface KyselyDatabase {
	User: User;
	Session: Session;
	SyncEntry: SyncEntry;
	Deletion: Deletion;
	CalDavEntry: CalDavEntry;
	CalDavEntryProject: CalDavEntryProject;
	CalDavPendingChange: CalDavPendingChange;
	Project: Project;
}

export const SqlMorpheusInstructions: DatabaseInstructions = {
	dialect: "Sqlite",
	version: 6,
	tables: [UserTable, SessionTable, SyncEntryTable, DeletionTable, CalDavEntryTable, CalDavEntryProjectTable, CalDavPendingChangeTable, ProjectTable],
	preMigration: (migrations) => {
		migrations.allowMigration(3, "SyncEntry", "recreateTable");
		migrations.allowMigration(4, "SyncEntry", "dropColumn", "lastSync");
		migrations.allowMigration(6, "User", "dropColumn", "timezone");
		migrations.allowMigration(6, "CalDavEntry", "dropColumn", "groupSyncIdHash");
	}
};