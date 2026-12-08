import { Inject, Injectable, Logger } from "@nestjs/common";
import { Cron, CronExpression } from "@nestjs/schedule";
import { Kysely } from "kysely";
import { KyselyDatabase } from "./database/definitions";
import { UserTable } from "./database/tables/User";
import { PaymentResponseData } from "./user.service";
import { hashSecret } from "./hash";

const DAY_MS = 24 * 60 * 60 * 1000;
const DEMO_DAYS = 14;
const REVENUE_CAT_SUBSCRIBERS_URL = "https://api.revenuecat.com/v1/subscribers/";
/** Domain part of the hashed app user id of cloud users (see SyncState.generateSyncAppUserId in client/lib/database/sync_state/sync_states.dart) */
const CLOUD_DOMAIN = "cloud";
/** Prefix of hashed sync app user ids, must match appUserIdTypeSync in client/lib/constants.dart */
const APP_USER_ID_TYPE_SYNC = "Sync";


/** Shops a subscription can be bought in (stored in User.shop) and the environment variables of their API keys */
export const SHOP_API_KEYS = {
	test: "REVENUE_CAT_TEST",
	android: "REVENUE_CAT_ANDROID",
	ios: "REVENUE_CAT_IOS",
	macos: "REVENUE_CAT_MACOS",
	web: "REVENUE_CAT_WEB",
} as const;
export type Shop = keyof typeof SHOP_API_KEYS;

type CheckedUser = Pick<UserTable, "userId" | "userToken" | "shop" | "isDemo" | "paymentExpiresDate">;

/** Expiration of a subscription that never expires (lifetime purchase) */
export const LIFETIME_EXPIRATION = Number.MAX_SAFE_INTEGER;

/**
 * Payments of the cloud sync (only active if the environment variable `IS_CLOUD` is set).
 * New users get a demo period of `DEMO_DAYS` days. Afterward, the subscription is checked via the RevenueCat v1 API.
 * The result is stored in Session.paymentExpired, so that requests do not need to check the user.
 */
@Injectable()
export class PaymentService {
	private readonly logger = new Logger(PaymentService.name);
	public readonly isCloud: boolean;

	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;

	constructor(db: Kysely<KyselyDatabase>) {
		this.db = db;
		
		const value = process.env.IS_CLOUD?.trim().toLowerCase();
		this.isCloud = !!value && value !== "false" && value !== "0";
	}

	private getCloudAppUserId(user: Pick<UserTable, "userId" | "userToken">) {
		return `${APP_USER_ID_TYPE_SYNC}-${hashSecret(`${CLOUD_DOMAIN}-${user.userId}-${user.userToken}`)}`;
	}
	
	/** Values of a new user */
	newUserValues(now: number = Date.now()): { isDemo?: boolean; paymentExpiresDate?: number } {
		return this.isCloud ? { isDemo: true, paymentExpiresDate: now + DEMO_DAYS * DAY_MS } : {};
	}

	/** Whether new sessions of [userId] have to be marked as {@link Session.paymentExpired} */
	async isPaymentExpired(userId: number, now: number = Date.now()): Promise<boolean> {
		if(!this.isCloud) {
			return false;
		}
		const user = await this.db
			.selectFrom("User")
			.select("paymentExpiresDate")
			.where("userId", "=", userId)
			.executeTakeFirst();
		return (user?.paymentExpiresDate ?? 0) < now;
	}

	/**
	 * Locks the sessions of users whose demo period ended and checks the subscriptions of users whose subscription
	 * expired (and were not checked yet).
	 */
	@Cron(CronExpression.EVERY_DAY_AT_MIDNIGHT)
	async checkPayments(now: number = Date.now()): Promise<void> {
		if(!this.isCloud) {
			return;
		}
		await this.db
			.updateTable("Session")
			.set({ paymentExpired: true })
			.where("userId", "in", (eb) => eb
				.selectFrom("User")
				.select("userId")
				.where("isDemo", "=", true)
				.where("noPaymentSince", "=", 0)
				.where("paymentExpiresDate", "<", now)
			).execute();
		
		await this.db
			.updateTable("User")
			.set({ noPaymentSince: Date.now() })
			.where("isDemo", "=", true)
			.where("noPaymentSince", "=", 0)
			.where("paymentExpiresDate", "<", now)
			.execute();

		const users = await this.db
			.selectFrom("User")
			.select(["userId", "userToken", "shop", "isDemo", "paymentExpiresDate"])
			.where("isDemo", "=", false)
			.where("noPaymentSince", "=", 0)
			.where("paymentExpiresDate", "<", now)
			.execute();
		for(const user of users) {
			try {
				await this.checkSubscription(user, now);
			}
			catch(e) {
				// Probably a network problem. The user is checked again tomorrow
				this.logger.error(`Could not check the subscription of user ${user.userId}: ${e}`);
			}
		}
	}

	/**
	 * Called by the client after a subscription was bought (or restored) in [shop] (see {@link SHOP_API_KEYS}).
	 * Saves the shop and checks the subscription right away instead of waiting for {@link checkPayments}.
	 */
	async confirmCloudPayment(userId: number, shop?: string): Promise<PaymentResponseData> {
		if(!shop || !Object.hasOwn(SHOP_API_KEYS, shop)) {
			return { success: false, message: "errorUnknownShop" };
		}
		if(this.isCloud) {
			await this.db.updateTable("User").set({ shop }).where("userId", "=", userId).execute();
			const user = await this.db
				.selectFrom("User")
				.select(["userId", "userToken", "shop", "isDemo", "paymentExpiresDate"])
				.where("userId", "=", userId)
				.executeTakeFirstOrThrow();
			try {
				const { isDemo, demoExpiresDate } = await this.checkSubscription(user, Date.now());
				return { success: true, data: {isDemo, demoExpiresDate } };
			}
			catch(e) {
				this.logger.error(`Could not check the subscription of user ${userId}: ${e}`);
				return { success: false, message: "errorPaymentCheckFailed" };
			}
		}
		return { success: true };
	}

	/**
	 * Updates {@link User.paymentExpiresDate} and unlocks [user] if it has an active subscription.
	 * Otherwise, locks [user] unless its demo period (or the paid period) did not end yet.
	 */
	private async checkSubscription(user: CheckedUser, now: number): Promise<{ isDemo: boolean, demoExpiresDate: number }> {
		const apiKey = this.apiKey(user.shop);
		if(!apiKey) {
			// Locking users because of a configuration error would be worse than giving them more time
			this.logger.error(`No RevenueCat API key for shop "${user.shop}" of user ${user.userId}`);
		}
		else {
			const expiration = await this.loadExpiration(this.getCloudAppUserId(user), apiKey);
			if(expiration !== undefined && expiration >= now) {
				await this.db
					.updateTable("User")
					.set({paymentExpiresDate: expiration, isDemo: false, noPaymentSince: 0})
					.where("userId", "=", user.userId)
					.execute();
				await this.setPaymentExpired(user.userId, false);
				return { isDemo: false, demoExpiresDate: 0 };
			} else if(user.paymentExpiresDate < now) {
				await this.db
					.updateTable("User")
					.set({noPaymentSince: Date.now()})
					.where("userId", "=", user.userId)
					.execute();
				await this.setPaymentExpired(user.userId, true);
			}
		}
		return { isDemo: user.isDemo, demoExpiresDate: user.isDemo ? user.paymentExpiresDate : 0 };
	}

	private async setPaymentExpired(userId: number, paymentExpired: boolean): Promise<void> {
		await this.db
			.updateTable("Session")
			.set({ paymentExpired })
			.where("userId", "=", userId)
			.execute();
	}

	private apiKey(shop: string | null): string | undefined {
		if(!shop || !Object.hasOwn(SHOP_API_KEYS, shop)) {
			return undefined;
		}
		return process.env[SHOP_API_KEYS[shop as Shop]] || undefined;
	}

	/**
	 * Latest expiration (including grace periods) of the cloud sync entitlement of [appUserId],
	 * {@link LIFETIME_EXPIRATION} if it never expires and undefined if it was never bought.
	 */
	private async loadExpiration(appUserId: string, apiKey: string): Promise<number | undefined> {
		const entitlementName = process.env.REVENUE_CAT_ENTITLEMENT_CLOUD_SYNC;
		if(!entitlementName) {
			throw new Error("REVENUE_CAT_ENTITLEMENT_CLOUD_SYNC is not set");
		}
		const response = await fetch(`${REVENUE_CAT_SUBSCRIBERS_URL}${encodeURIComponent(appUserId)}`, {
			headers: { Authorization: `Bearer ${apiKey}`, "Content-Type": "application/json" },
		});
		if(!response.ok) {
			throw new Error(`RevenueCat responded with status ${response.status}`);
		}
		const body = await response.json();
		const entitlement = body?.subscriber?.entitlements?.[entitlementName];
		if(!entitlement) {
			return undefined;
		}
		if(entitlement.expires_date === null) {
			return LIFETIME_EXPIRATION;
		}
		const dates = [entitlement.expires_date, entitlement.grace_period_expires_date]
			.filter((date): date is string => typeof date === "string")
			.map((date) => Date.parse(date))
			.filter((date) => !Number.isNaN(date));
		return dates.length ? Math.max(...dates) : undefined;
	}
}
