import { User, UserTable } from "./tables/User";
import { Session, SessionTable } from "./tables/Session";
import { SyncEntry, SyncEntryTable } from "./tables/SyncEntry";
import { Deletion, DeletionTable } from "./tables/Deletion";
import { JoinRequest, JoinRequestTable } from "./tables/JoinRequest";
import { Team, TeamTable } from "./tables/Team";
import { TeamPermission, TeamPermissionTable } from "./tables/TeamPermission";
import { Share, ShareTable } from "./tables/Share";
import { DatabaseInstructions } from "sqlmorpheus";

export interface KyselyDatabase {
	User: User;
	Session: Session;
	SyncEntry: SyncEntry;
	Deletion: Deletion;
	JoinRequests: JoinRequest;
	Teams: Team;
	TeamPermissions: TeamPermission;
	Shares: Share;
}

export const SqlMorpheusInstructions: DatabaseInstructions = {
	dialect: "Sqlite",
	version: 26,
	tables: [UserTable, SessionTable, SyncEntryTable, DeletionTable, JoinRequestTable, TeamTable, TeamPermissionTable, ShareTable],
	preMigration: (migrations, _dbAccess) => {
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
		// Shares of tasks were added: Shares have a type and the syncIdHash of the shared entry
		migrations.renameTable(25, "ProjectShares", "Shares");
		migrations.renameColumn(25, "Shares", "projectShareId", "shareId");
		migrations.renameColumn(25, "Shares", "projectIdHash", "entryIdHash");
		migrations.allowMigration(25, "Shares", "alterPrimaryKey");
		migrations.allowMigration(25, "Shares", "recreateTable");
		migrations.allowMigration(25, "Shares", "dropIndex", "ProjectShares_userId_projectIdHash_idx");
	}
};