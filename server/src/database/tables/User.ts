import { Generated, Insertable } from "kysely";
import { DataType, Index, TableClass } from "sqlmorpheus";

export interface User {
	userId: Generated<number>;
	userName: string;
	/** Optional and unique (stored in lower case). Only used to restore the account or to inform about security breaches */
	email: string | null;
}

@TableClass("User", "userId")
@Index<UserTable>(["email"], { unique: true })
export class UserTable implements Insertable<User> {
	userId: number = 0;
	userName: string = "";
	@DataType("string")
	email: string | null = null;
}