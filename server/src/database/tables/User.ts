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
	/** When the cloud sync was not paid for anymore, 0 while it is paid for (or was never checked, e.g. on self-hosted servers) */
	noPaymentSince: Generated<number>;
	/**
	 * When the user was warned that the account will be deleted (see UserService.deleteInactiveUsers), even if the email
	 * could not be sent. Null if not warned (again) since the last payment or the last connected device
	 */
	warningEmailSent: number | null;
	/** RevenueCat app user id whose pro_sync or cloud_sync subscription applies to this user. Unique among users and not used by a team */
	purchaseId: string | null;
}

@TableClass("User", "userId")
@Index<UserTable>(["email"], { unique: true })
@Index<UserTable>(["purchaseId"], { unique: true })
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
	@DataType("number")
	warningEmailSent: number | null = null;
	@DataType("string")
	purchaseId: string | null = null;
}