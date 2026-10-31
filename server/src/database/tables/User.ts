import { Generated, Insertable } from "kysely";
import { TableClass } from "sqlmorpheus";

export interface User {
	userId: Generated<number>;
	userName: string;
	password: string;
	// IANA time zone name (e.g. `Europe/Vienna`). Empty means UTC
	timezone: Generated<string>;
}

@TableClass("User", "userId")
export class UserTable implements Insertable<User> {
	userId: number = 0;
	userName: string = "";
	password: string = "";
	timezone: string = "";
}