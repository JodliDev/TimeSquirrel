import { User, UserTable } from "./tables/User";
import { Session, SessionTable } from "./tables/Session";
import { SyncEntry, SyncEntryTable } from "./tables/SyncEntry";
import { Deletion, DeletionTable } from "./tables/Deletion";
import { CalDavEntry, CalDavEntryTable } from "./tables/CalDavEntry";
import { Project, ProjectTable } from "./tables/Project";
import { DatabaseInstructions } from "sqlmorpheus";

export interface KyselyDatabase {
	User: User;
	Session: Session;
	SyncEntry: SyncEntry;
	Deletion: Deletion;
	CalDavEntry: CalDavEntry;
	Project: Project;
}

export const SqlMorpheusInstructions: DatabaseInstructions = {
	dialect: "Sqlite",
	version: 10,
	tables: [UserTable, SessionTable, SyncEntryTable, DeletionTable, CalDavEntryTable, ProjectTable],
	preMigration: (migrations, _dbAccess, fromVersion) => {
		migrations.allowMigration(3, "SyncEntry", "recreateTable");
		migrations.allowMigration(4, "SyncEntry", "dropColumn", "lastSync");
		migrations.allowMigration(6, "User", "dropColumn", "timezone");
		migrations.allowMigration(6, "CalDavEntry", "dropColumn", "groupSyncIdHash");
		migrations.allowMigration(7, "CalDavEntry", "dropColumn", "renderVersion");
		migrations.allowMigration(8, "CalDavEntryProject", "dropTable");
		migrations.allowMigration(8, "Project", "dropColumn", "cssColor");
		migrations.allowMigration(9, "CalDavSyncState", "dropTable");
		migrations.allowMigration(10, "CalDavPendingChange", "dropTable");
		// Since version 10, CalDAV entries are rebuilt during the sync instead of collecting pending changes.
		// Entries of users with pending changes are outdated and are rebuilt on their next CalDAV request
		if(fromVersion >= 8 && fromVersion < 10) {
			return { up: "DELETE FROM CalDavEntry WHERE userId IN (SELECT userId FROM CalDavPendingChange);", down: "" };
		}
	},
	postMigration: (_dbAccess, fromVersion) => {
		// Version 8 has one calendar per project. CalDAV entries are rebuilt on the next CalDAV request
		if(fromVersion > 0 && fromVersion < 8) {
			return { up: "DELETE FROM CalDavEntry;", down: "" };
		}
		return { up: "", down: "" };
	},
};

/**
 * Indices that sqlmorpheus can not declare. They are created after every migration (a recreated table loses its indices)
 */
export const DatabaseIndices = [
	"CREATE INDEX IF NOT EXISTS Session_userId ON Session (userId)",
	"CREATE INDEX IF NOT EXISTS SyncEntry_userId_syncIdHash ON SyncEntry (userId, syncIdHash)",
	"CREATE INDEX IF NOT EXISTS SyncEntry_userId_syncDate ON SyncEntry (userId, syncDate)",
	"CREATE INDEX IF NOT EXISTS Deletion_userId_syncIdHash ON Deletion (userId, syncIdHash)",
	"CREATE INDEX IF NOT EXISTS CalDavEntry_userId_syncIdHash ON CalDavEntry (userId, syncIdHash)",
	// A resource exists once per calendar. Also prevents duplicates from simultaneous requests
	"CREATE UNIQUE INDEX IF NOT EXISTS CalDavEntry_userId_calendarId_syncIdHash ON CalDavEntry (userId, calendarId, syncIdHash)",
	"CREATE INDEX IF NOT EXISTS CalDavEntry_userId_groupSyncIdHash ON CalDavEntry (userId, groupSyncIdHash)",
	"CREATE INDEX IF NOT EXISTS Project_userId_syncIdHash ON Project (userId, syncIdHash)",
];
