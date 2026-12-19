import { User, UserTable } from "./tables/User";
import { Session, SessionTable } from "./tables/Session";
import { SyncEntry, SyncEntryTable } from "./tables/SyncEntry";
import { Deletion, DeletionTable } from "./tables/Deletion";
import { JoinRequest, JoinRequestTable } from "./tables/JoinRequest";
import { Team, TeamTable } from "./tables/Team";
import { TeamPermission, TeamPermissionTable } from "./tables/TeamPermission";
import { ProjectShare, ProjectShareTable } from "./tables/ProjectShare";
import { DatabaseInstructions } from "sqlmorpheus";

export interface KyselyDatabase {
	User: User;
	Session: Session;
	SyncEntry: SyncEntry;
	Deletion: Deletion;
	JoinRequests: JoinRequest;
	Teams: Team;
	TeamPermissions: TeamPermission;
	ProjectShares: ProjectShare;
}

export const SqlMorpheusInstructions: DatabaseInstructions = {
	dialect: "Sqlite",
	version: 24,
	tables: [UserTable, SessionTable, SyncEntryTable, DeletionTable, JoinRequestTable, TeamTable, TeamPermissionTable, ProjectShareTable],
	preMigration: (migrations) => {
		migrations.allowMigration(3, "SyncEntry", "recreateTable");
		migrations.allowMigration(4, "SyncEntry", "dropColumn", "lastSync");
		migrations.allowMigration(7, "User", "dropColumn", "password");
		migrations.allowMigration(10, "JoinRequests", "recreateTable");
		migrations.renameColumn(13, "User", "userName", "userToken");
		// Foreign keys for teams
		migrations.allowMigration(14, "SyncEntry", "recreateTable");
		migrations.allowMigration(14, "Deletion", "recreateTable");
		migrations.allowMigration(14, "JoinRequests", "recreateTable");
		// Replaced by the isAdmin and canWrite columns (teams were not deployed yet, so nothing is converted)
		// migrations.allowMigration(15, "TeamPermissions", "dropColumn", "permission");
		// Replaced by permissions per table (teams were not deployed yet, so nothing is converted)
		migrations.allowMigration(16, "TeamPermissions", "dropColumn", "canWrite");
		migrations.allowMigration(17, "TeamPermissions", "dropColumn", "recordings");
		// The tokens that are sent to the client are now derived from these passwords (see hash.ts)
		migrations.renameColumn(19, "User", "userToken", "userPassword");
		migrations.renameColumn(19, "Teams", "teamToken", "teamPassword");
		migrations.allowMigration(21, "SyncEntry", "recreateTable");
		migrations.allowMigration(21, "Deletion", "recreateTable");
		migrations.allowMigration(21, "Session", "recreateTable");
		migrations.allowMigration(21, "SyncEntry", "alterForeignKey", "userId");
		migrations.allowMigration(21, "Deletion", "alterForeignKey", "userId");
		migrations.allowMigration(22, "Teams", "recreateTable");
		// Only used for the hashed app user ids, which were replaced by purchase ids
		migrations.allowMigration(23, "User", "dropColumn", "userPassword");
		migrations.allowMigration(23, "Teams", "dropColumn", "teamPassword");
		
	}
};