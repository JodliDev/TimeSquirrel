import { Generated, Insertable } from "kysely";
import { DataType, ForeignKey, TableClass } from "sqlmorpheus";
import { UserTable } from "./User";

/**
 * A new device that wants to join an existing user.
 * The existing device claims the request via {@link joinCode} and approves it, the new device accepts it via its join secret.
 */
export interface JoinRequest {
	joinRequestId: Generated<number>;
	joinCode: number;
	codeDate: number;
	/** SHA-256 hash of the join secret that only the new device knows */
	joinSecretHash: string;
	newDescription: string;
	/** User of the existing device that searched for {@link joinCode} first */
	claimedUserId: number | null;
	existingDescription: string | null;
	approved: Generated<boolean>;
}

@TableClass("JoinRequests", "joinRequestId")
export class JoinRequestTable implements Insertable<JoinRequest> {
	joinRequestId: number = 0;
	joinCode: number = 0;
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
}
