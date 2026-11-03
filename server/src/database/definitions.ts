import { User, UserTable } from "./tables/User";
import { Session, SessionTable } from "./tables/Session";
import { SyncEntry, SyncEntryTable } from "./tables/SyncEntry";
import { Deletion, DeletionTable } from "./tables/Deletion";
import { CalDavTombstone, CalDavTombstoneTable } from "./tables/CalDavTombstone";
import { DatabaseInstructions } from "sqlmorpheus";

export interface KyselyDatabase {
	User: User;
	Session: Session;
	SyncEntry: SyncEntry;
	Deletion: Deletion;
	CalDavTombstone: CalDavTombstone;
}

export const SqlMorpheusInstructions: DatabaseInstructions = {
	dialect: "Sqlite",
	version: 11,
	tables: [UserTable, SessionTable, SyncEntryTable, DeletionTable, CalDavTombstoneTable],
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
		// Since version 11, CalDAV data is stored in SyncEntry and projects are read from their SyncEntry
		migrations.allowMigration(11, "CalDavEntry", "dropTable");
		migrations.allowMigration(11, "Project", "dropTable");
	},
	postMigration: (_dbAccess, fromVersion) => {
		// The CalDAV columns of existing timeblocks are generated on startup (see CalDavService.onModuleInit())
		if(fromVersion > 0 && fromVersion < 11) {
			return {
				up: "UPDATE SyncEntry SET projectId = nullif(json_extract(payload, '$.projectId'), ''), overrideFor = nullif(json_extract(payload, '$.overrideFor'), '');",
				down: "",
			};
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
	"CREATE INDEX IF NOT EXISTS SyncEntry_userId_overrideFor ON SyncEntry (userId, overrideFor)",
	"CREATE INDEX IF NOT EXISTS SyncEntry_userId_projectId ON SyncEntry (userId, projectId)",
	"CREATE INDEX IF NOT EXISTS SyncEntry_userId_calDavResourceId ON SyncEntry (userId, calDavResourceId)",
	// A resource has at most one tombstone per calendar
	"CREATE UNIQUE INDEX IF NOT EXISTS CalDavTombstone_userId_calendarId_resourceId ON CalDavTombstone (userId, calendarId, resourceId)",
];
