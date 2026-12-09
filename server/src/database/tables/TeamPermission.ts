import { Generated, Insertable } from "kysely";
import { DataType, ForeignKey, Index, TableClass } from "sqlmorpheus";
import { UserTable } from "./User";
import { TeamTable } from "./Team";

/** Can manage the team (members, permissions, label) and change entries of other members */
export const TEAM_PERMISSION_ADMIN = "admin";
/** Can change (and delete) entries of other members, except their recordings */
export const TEAM_PERMISSION_WRITE = "write";
/** null for normal members (who can only change their own entries) */
export type TeamPermissionValue = typeof TEAM_PERMISSION_ADMIN | typeof TEAM_PERMISSION_WRITE | null;

/** Membership of a user in a team */
export interface TeamPermission {
	teamPermissionId: Generated<number>;
	teamId: number;
	userId: number;
	permission: string | null;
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
	@DataType("string")
	permission: string | null = null;
}
