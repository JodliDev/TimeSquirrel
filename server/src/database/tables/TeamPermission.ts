import { Generated, Insertable } from "kysely";
import { ForeignKey, Index, TableClass } from "sqlmorpheus";
import { UserTable } from "./User";
import { TeamTable } from "./Team";

/** Permissions of a member in its team. Members without any permission can only change their own entries */
export interface TeamPermissions {
	/** Can manage the team (members, permissions, label) and change all entries of other members (implies canWrite) */
	isAdmin: boolean;
	/** Can change (and delete) entries of other members, except their recordings */
	canWrite: boolean;
}

export const NO_TEAM_PERMISSIONS: TeamPermissions = { isAdmin: false, canWrite: false };

/** Converts the permission columns (which are returned as 0 or 1 by sqlite) */
export function toTeamPermissions(row: { isAdmin: boolean | number; canWrite: boolean | number }): TeamPermissions {
	return { isAdmin: !!row.isAdmin, canWrite: !!row.canWrite };
}

/** Membership of a user in a team */
export interface TeamPermission {
	teamPermissionId: Generated<number>;
	teamId: number;
	userId: number;
	isAdmin: Generated<boolean>;
	canWrite: Generated<boolean>;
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
	canWrite: boolean = false;
}
