import { Generated, Insertable } from "kysely";
import { ForeignKey, Index, TableClass } from "sqlmorpheus";
import { UserTable } from "./User";
import { TeamTable } from "./Team";

/**
 * Permissions of a member in its team (each one is a column of {@link TeamPermissionTable}).
 * Members can always change their own entries. Team projects are always visible to all members.
 * See canReadTeam, canCreateTeam and canWriteTeam in auth/scope.ts.
 */
export const TEAM_PERMISSION_KEYS = [
	/** Can manage the team (members, permissions, label) and has all other permissions */
	"isAdmin",
	/** Receives the tasks of other members */
	"readTasks",
	/** Can change (and delete) tasks of other members (implies readTasks) */
	"writeTasks",
	"createTasks",
	/** Receives the timeblocks of other members */
	"readTimeblocks",
	/** Can change (and delete) timeblocks of other members (implies readTimeblocks) */
	"writeTimeblocks",
	"createTimeblocks",
	/** Receives the recordings of other members (which only admins can change) */
	"readRecordings",
	/** Can create team recordings */
	"createRecordings",
	/** Can change (and delete) projects of other members (deleting a project deletes all its entries) */
	"writeProjects",
	"createProjects",
] as const;
export type TeamPermissionKey = typeof TEAM_PERMISSION_KEYS[number];
export type TeamPermissions = Record<TeamPermissionKey, boolean>;

export const NO_TEAM_PERMISSIONS: TeamPermissions = {
	isAdmin: false,
	readTasks: false,
	writeTasks: false,
	createTasks: false,
	readTimeblocks: false,
	writeTimeblocks: false,
	createTimeblocks: false,
	readRecordings: false,
	createRecordings: false,
	writeProjects: false,
	createProjects: false,
};
// export const TEAM_PERMISSION_KEYS = NO_TEAM_PERMISSIONS.keys();

/** Permissions of new members */
export const DEFAULT_MEMBER_PERMISSIONS: TeamPermissions = {
	...NO_TEAM_PERMISSIONS,
	readTasks: true,
	writeTasks: true,
	createTasks: true,
	readTimeblocks: true,
};

/** Permissions of the creator of a team */
export const TEAM_CREATOR_PERMISSIONS: TeamPermissions = { ...NO_TEAM_PERMISSIONS, isAdmin: true };

/** The permission columns, prefixed with the table name (e.g. for joins) */
export const TEAM_PERMISSION_COLUMNS = TEAM_PERMISSION_KEYS.map((key) => `TeamPermissions.${key}` as const);

/** Converts the permission columns (which are returned as 0 or 1 by sqlite, or null by a left join) */
export function toTeamPermissions(row: { [K in TeamPermissionKey]?: boolean | number | null }): TeamPermissions {
	const permissions = { ...NO_TEAM_PERMISSIONS };
	for(const key of TEAM_PERMISSION_KEYS) {
		permissions[key] = !!row[key];
	}
	return permissions;
}

type TeamPermissionColumns = { [K in TeamPermissionKey]: Generated<boolean> };

/** Membership of a user in a team */
export interface TeamPermission extends TeamPermissionColumns {
	teamPermissionId: Generated<number>;
	teamId: number;
	userId: number;
}

@Index<TeamPermissionTable>(["userId"])
@Index<TeamPermissionTable>(["teamId"])
@TableClass("TeamPermissions", "teamPermissionId")
export class TeamPermissionTable implements Insertable<TeamPermission> {
	teamPermissionId: number = 0;
	@ForeignKey(TeamTable, "teamId", { onDelete: "CASCADE" })
	teamId: number = 0;
	@ForeignKey(UserTable, "userId", { onDelete: "CASCADE" })
	userId: number = 0;
	isAdmin: boolean = false;
	readTasks: boolean = false;
	writeTasks: boolean = false;
	createTasks: boolean = false;
	readTimeblocks: boolean = false;
	writeTimeblocks: boolean = false;
	createTimeblocks: boolean = false;
	readRecordings: boolean = false;
	createRecordings: boolean = false;
	writeProjects: boolean = false;
	createProjects: boolean = false;
}
