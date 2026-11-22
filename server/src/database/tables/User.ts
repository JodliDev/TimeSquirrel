import { Generated, Insertable } from "kysely";
import { TableClass } from "sqlmorpheus";

export interface User {
	userId: Generated<number>;
	userName: string;
}

@TableClass("User", "userId")
export class UserTable implements Insertable<User> {
	userId: number = 0;
	userName: string = "";
}