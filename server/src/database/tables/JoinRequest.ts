import { Generated, Insertable } from "kysely";
import { DataType, ForeignKey, TableClass } from "sqlmorpheus";
import { UserTable } from "./User";
import { TeamTable } from "./Team";

/**
 * A new device that wants to join an existing user.
 * The existing device claims the request via {@link joinCode} and approves it, the new device accepts it via its join secret.
 */
export interface JoinRequest {
	joinRequestId: Generated<number>;
	/** Upper case, see JoinService.generateJoinCode */
	joinCode: string;
	codeDate: number;
	/** SHA-256 hash of the join secret that only the new device knows */
	joinSecretHash: string;
	newDescription: string;
	/** User of the existing device that searched for {@link joinCode} first */
	claimedUserId: number | null;
	existingDescription: string | null;
	approved: Generated<boolean>;
	/** Whether the join code was sent to the email address of {@link claimedUserId} (see JoinService.requestEmail) */
	isEmail: Generated<boolean>;
	/** Number of wrong join codes that were sent for email requests */
	failedAttempts: Generated<number>;
	/** Whether this is a request of an existing user to join a team (see TeamService) instead of a new device */
	isTeam: Generated<boolean>;
	/** User that wants to join a team (only for team requests) */
	requestingUserId: number | null;
	/** Team of {@link claimedUserId} (only for team requests) */
	teamId: number | null;
}

@TableClass("JoinRequests", "joinRequestId")
export class JoinRequestTable implements Insertable<JoinRequest> {
	joinRequestId: number = 0;
	joinCode: string = "";
	@DataType("dateTime")
	codeDate: number = 0;
	joinSecretHash: string = "";
	newDescription: string = "";
	@ForeignKey(UserTable, "userId", { onDelete: "CASCADE" })
	@DataType("number")
	claimedUserId: number | null = null;
	@DataType("string")
	existingDescription: string | null = null;
	approved: boolean = false;
	isEmail: boolean = false;
	failedAttempts: number = 0;
	isTeam: boolean = false;
	@ForeignKey(UserTable, "userId", { onDelete: "CASCADE" })
	@DataType("number")
	requestingUserId: number | null = null;
	@ForeignKey(TeamTable, "teamId", { onDelete: "CASCADE" })
	@DataType("number")
	teamId: number | null = null;
}
