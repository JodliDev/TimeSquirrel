import { Generated, Insertable } from "kysely";
import { DataType, TableClass } from "sqlmorpheus";

export interface Session {
	sessionId: Generated<number>;
	userId: number;
	token: string;
	expires: number;
	description: string;
	lastSync?: number;
	// CalDAV sessions can only be used for the CalDAV endpoint
	isCalDav: Generated<boolean>;
}

@TableClass("Session", "sessionId")
export class SessionTable implements Insertable<Session> {
	sessionId: number = 0;
	userId: number = 0;
	token: string = "";
	expires: number = 0;
	description: string = "";
	@DataType("dateTime")
	lastSync: number = 0;
	isCalDav: boolean = false;
}
