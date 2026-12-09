import { Expression, ExpressionBuilder, SqlBool } from "kysely";
import { TEAM_PERMISSION_ADMIN, TEAM_PERMISSION_WRITE } from "../database/tables/TeamPermission";
// Only used at call time, so the circular import with sync.service is fine
import { RECORDINGS_TABLE } from "../sync.service";

/** The user of a session together with its team (see SessionGuard) */
export interface UserScope {
	userId: number;
	/** null if the user is not part of a team */
	teamId: number | null;
	/** Permission of the user in its team (see TeamPermission) */
	permission: string | null;
}

/**
 * Filter of a query of a table with userId and teamId columns (SyncEntry or Deletion).
 * Typed loosely, since Kysely cannot type filters that work for several tables.
 */
// eslint-disable-next-line @typescript-eslint/no-explicit-any
type ScopeFilter = (eb: ExpressionBuilder<any, any>) => Expression<SqlBool>;

export function isTeamAdmin(scope: UserScope): boolean {
	return scope.teamId !== null && scope.permission === TEAM_PERMISSION_ADMIN;
}

/** Whether [scope] can change entries of other members of its team (admins and members with write permission) */
export function canWriteTeam(scope: UserScope): boolean {
	return scope.teamId !== null && (scope.permission === TEAM_PERMISSION_ADMIN || scope.permission === TEAM_PERMISSION_WRITE);
}

/** Entries that [scope] can see: its own personal entries and all entries of its team */
export function visibleTo(scope: UserScope): ScopeFilter {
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
 * Entries of other teams can never be changed, entries of other users only with {@link canWriteTeam}.
 * Recordings of other users can only be changed by admins.
 */
export function canEdit(scope: UserScope, entry: { userId: number; teamId: number | null; tableName: string }): boolean {
	if(entry.teamId !== null && entry.teamId !== scope.teamId) {
		return false;
	}
	if(entry.userId === scope.userId) {
		return true;
	}
	return entry.teamId !== null && (entry.tableName === RECORDINGS_TABLE ? isTeamAdmin(scope) : canWriteTeam(scope));
}
