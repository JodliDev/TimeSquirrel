import { Generated, Insertable } from "kysely";
import { DataType, Index, TableClass } from "sqlmorpheus";

export interface User {
	userId: Generated<number>;
	/** Random secret of the user. Never sent to the client, which only gets its hash (see getUserToken in hash.ts) */
	userPassword: string;
	/** Name that is shown to other members of the team */
	userLabel: Generated<string>;
	/** Optional and unique (stored in lower case). Only used to restore the account or to inform about security breaches */
	email: string | null;
	/** Until when the cloud sync is paid for (or the end of the demo period if {@link isDemo}). Only used on cloud servers */
	paymentExpiresDate: Generated<number>;
	/** Shop (see Shop in revenue-cat.service.ts) of the subscription, null if none was bought yet */
	shop: string | null;
	/** Whether the user has no (active) subscription */
	isDemo: Generated<boolean>;
	noPaymentSince: Generated<number>;
}

@TableClass("User", "userId")
@Index<UserTable>(["email"], { unique: true })
export class UserTable implements Insertable<User> {
	userId: number = 0;
	userPassword: string = "";
	userLabel: string = "";
	@DataType("string")
	email: string | null = null;
	paymentExpiresDate: number = 0;
	@DataType("string")
	shop: string | null = null;
	isDemo: boolean = true;
	noPaymentSince: number = 0;
}