import { Generated, Insertable } from "kysely";
import { TableClass } from "sqlmorpheus";

export interface Session {
	sessionId: Generated<number>;
	userId: number;
	token: string;
	expires: number;
	description: string;
}

@TableClass("Session", "sessionId")
export class SessionTable implements Insertable<Session> {
	sessionId: number = 0;
	userId: number = 0;
	token: string = "";
	expires: number = 0;
	description: string = "";
}
