import { Expression, ExpressionBuilder, SqlBool } from "kysely";
import type { TeamPermissions } from "../database/tables/TeamPermission";
// Only used at call time, so the circular import with sync.service is fine
import { PROJECT_TABLE, RECORDINGS_TABLE, SYNC_TABLES, TASK_TABLE, TIMEBLOCK_TABLE } from "../services/sync.service";

/** The user of a session together with its team (see SessionGuard) */
export interface UserScope {
	userId: number;
	/** null if the user is not part of a team */
	teamId: number | null;
	/** Permissions of the user in its team, null if the user is not part of a team */
	permissions: TeamPermissions | null;
}

/**
 * Filter of a query of a table with userId and teamId columns (SyncEntry or Deletion).
 * Typed loosely, since Kysely cannot type filters that work for several tables.
 */
// eslint-disable-next-line @typescript-eslint/no-explicit-any
type ScopeFilter = (eb: ExpressionBuilder<any, any>) => Expression<SqlBool>;

export function isTeamAdmin(scope: UserScope): boolean {
	return !!scope.permissions?.isAdmin;
}

/**
 * Whether [scope] receives the team entries of other members in [tableName]. Own entries are always visible.
 * Admins can read everything, write permissions imply the read permission and team projects are always shared.
 */
export function canReadTeam(scope: UserScope, tableName: string): boolean {
	const permissions = scope.permissions;
	if(!permissions) {
		return false;
	}
	switch(tableName) {
		case PROJECT_TABLE:
			return true;
		case TASK_TABLE:
			return permissions.isAdmin || permissions.readTasks || permissions.writeTasks;
		case TIMEBLOCK_TABLE:
			return permissions.isAdmin || permissions.readTimeblocks || permissions.writeTimeblocks;
		case RECORDINGS_TABLE:
			return permissions.isAdmin || permissions.readRecordings;
		default:
			return false;
	}
}

/** Whether [scope] can create team entries in [tableName] (or move its own entries into the team) */
export function canCreateTeam(scope: UserScope, tableName: string): boolean {
	const permissions = scope.permissions;
	if(!permissions) {
		return false;
	}
	switch(tableName) {
		case PROJECT_TABLE:
			return permissions.isAdmin || permissions.createProjects;
		case TASK_TABLE:
			return permissions.isAdmin || permissions.createTasks;
		case TIMEBLOCK_TABLE:
			return permissions.isAdmin || permissions.createTimeblocks;
		case RECORDINGS_TABLE:
			return permissions.isAdmin || permissions.createRecordings;
		default:
			return false;
	}
}

/** Whether [scope] can change (and delete) team entries of other members in [tableName]. Recordings only for admins. */
export function canWriteTeam(scope: UserScope, tableName: string): boolean {
	const permissions = scope.permissions;
	if(!permissions) {
		return false;
	}
	switch(tableName) {
		case PROJECT_TABLE:
			return permissions.isAdmin || permissions.writeProjects;
		case TASK_TABLE:
			return permissions.isAdmin || permissions.writeTasks;
		case TIMEBLOCK_TABLE:
			return permissions.isAdmin || permissions.writeTimeblocks;
		case RECORDINGS_TABLE:
			return permissions.isAdmin;
		default:
			return false;
	}
}

/**
 * Entries that [scope] receives: its own personal entries, its own team entries
 * and the team entries of other members that it can read (see {@link canReadTeam}).
 * Use {@link inScope} to find existing entries (e.g. to apply changes).
 */
export function visibleTo(scope: UserScope): ScopeFilter {
	const teamId = scope.teamId;
	if(teamId === null) {
		return inScope(scope);
	}
	const readableTables = SYNC_TABLES.filter((tableName) => canReadTeam(scope, tableName));
	return (eb) => eb.or([
		eb.and([eb("userId", "=", scope.userId), eb("teamId", "is", null)]),
		eb.and([
			eb("teamId", "=", teamId),
			eb.or([eb("userId", "=", scope.userId), eb("tableName", "in", readableTables)]),
		]),
	]);
}

/** All entries that belong to [scope]: its own personal entries and all entries of its team (readable or not) */
export function inScope(scope: UserScope): ScopeFilter {
	return (eb) => {
		const ownPersonal = eb.and([
			eb("userId", "=", scope.userId),
			eb("teamId", "is", null),
		]);
		return scope.teamId === null
			? ownPersonal
			: eb.or([ownPersonal, eb("teamId", "=", scope.teamId)]);
	};
}

/**
 * Whether [scope] can change or delete [entry]:
 * Entries of other teams can never be changed, team entries of other users (or of deleted users, whose userId is null)
 * only with {@link canWriteTeam}.
 */
export function canEdit(scope: UserScope, entry: { userId: number | null; teamId: number | null; tableName: string }): boolean {
	if(entry.teamId !== null && entry.teamId !== scope.teamId) {
		return false;
	}
	if(entry.userId === scope.userId) {
		return true;
	}
	return entry.teamId !== null && canWriteTeam(scope, entry.tableName);
}
