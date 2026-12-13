import { Generated, Insertable } from "kysely";
import { DataType, ForeignKey, TableClass } from "sqlmorpheus";
import { UserTable } from "./User";

export interface Session {
	sessionId: Generated<number>;
	userId: number;
	/** SHA-256 hash of the token (see hashSecret). CalDAV tokens are stored as is, so they can be shown to the user again */
	token: string;
	expires: number;
	description: string;
	lastSync?: number;
	isCalDav: Generated<boolean>;
	paymentExpired: Generated<boolean>;
	/** Whether the team of the user has an active subscription (see Team.hasTeamPayment). Overrides {@link paymentExpired} */
	hasTeamPayment: Generated<boolean>;
	/** Version of the client app that last used this session */
	clientVersion: Generated<string>;
}

@TableClass("Session", "sessionId")
export class SessionTable implements Insertable<Session> {
	sessionId: number = 0;
	@ForeignKey(UserTable, "userId", { onDelete: "CASCADE" })
	userId: number = 0;
	token: string = "";
	expires: number = 0;
	description: string = "";
	@DataType("dateTime")
	lastSync: number = 0;
	isCalDav: boolean = false;
	paymentExpired: boolean = false;
	hasTeamPayment: boolean = false;
	clientVersion: string = "";
}
