import { Inject, Injectable, Logger } from "@nestjs/common";
import { Cron, CronExpression } from "@nestjs/schedule";
import { Kysely, Transaction } from "kysely";
import { KyselyDatabase } from "../database/definitions";
import { UserTable } from "../database/tables/User";
import { TeamTable } from "../database/tables/Team";
import { ServerResponse } from "../ServerResponse";
import {
	IS_CLOUD,
	REVENUE_CAT_ENTITLEMENT_CLOUD_SYNC,
	REVENUE_CAT_ENTITLEMENT_PRO_TEAM_5,
	REVENUE_CAT_ENTITLEMENT_PRO_TEAM_UNLIMITED,
} from "../environment";
import { isShop, RevenueCatService, Shop } from "./revenue-cat.service";
import type { UserScope } from "../auth/scope";
import { SyncNotifier } from "./sync-notifier.service";

const DAY_MS = 24 * 60 * 60 * 1000;
const DEMO_DAYS = 14;
/** RevenueCat allows up to 100 characters. App user ids of the client are much shorter */
const MAX_PURCHASE_ID_LENGTH = 100;

export interface PaymentResponseData extends ServerResponse {
	data?: {
		demoExpiresDate: number,
		isDemo: boolean
	}
}

export interface PurchaseIdsResponse extends ServerResponse {
	data?: {
		/** See User.purchaseId */
		user: string | null;
		/** See Team.purchaseId, null if the user is not part of a team */
		team: string | null;
	}
}

/** [purchaseId] and [shop] (see Shop in revenue-cat.service.ts) of a setPurchaseId request, or the error response if one is invalid */
function parsePurchaseId(purchaseId: unknown, shop: unknown): { purchaseId: string, shop: Shop } | null {
	if(typeof purchaseId !== "string" || !purchaseId || purchaseId.length > MAX_PURCHASE_ID_LENGTH) {
		return null;
	}
	if(typeof shop !== "string" || !isShop(shop)) {
		return null;
	}
	return { purchaseId, shop };
}

type CheckedUser = Pick<UserTable, "userId" | "purchaseId" | "shop" | "isDemo" | "paymentExpiresDate">;
type CheckedTeam = Pick<TeamTable, "teamId" | "purchaseId" | "shop" | "hasTeamPayment" | "paymentExpiresDate" | "memberLimit">;
const CHECKED_USER_COLUMNS = ["userId", "purchaseId", "shop", "isDemo", "paymentExpiresDate"] as const;
const CHECKED_TEAM_COLUMNS = ["teamId", "purchaseId", "shop", "hasTeamPayment", "paymentExpiresDate", "memberLimit"] as const;

/** Most members of a team with a pro_team_5 subscription (see Team.memberLimit) */
export const TEAM_5_MEMBER_LIMIT = 5;

export interface TeamPaymentResponseData extends ServerResponse {
	data?: {
		hasTeamPayment: boolean;
		paymentExpiresDate: number;
		/** See Team.memberLimit */
		memberLimit: number | null;
	}
}

/**
 * Payments of the cloud sync (only active if the environment variable `IS_CLOUD` is set).
 * New users get a demo period of `DEMO_DAYS` days. Afterward, the subscription is checked via the RevenueCat v1 API.
 * The result is stored in Session.paymentExpired, so that requests do not need to check the user.
 *
 * Teams can buy a subscription for all their members (only checked on cloud servers as well).
 * It is stored in Team.hasTeamPayment and copied into Session.hasTeamPayment of all members, which overrides Session.paymentExpired.
 */
@Injectable()
export class PaymentService {
	private readonly logger = new Logger(PaymentService.name);

	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;

	@Inject(RevenueCatService)
	private readonly revenueCat: RevenueCatService;

	@Inject(SyncNotifier)
	private readonly syncNotifier: SyncNotifier;

	constructor(db: Kysely<KyselyDatabase>, revenueCat: RevenueCatService, syncNotifier: SyncNotifier) {
		this.db = db;
		this.revenueCat = revenueCat;
		this.syncNotifier = syncNotifier;
	}

	/** Values of a new user */
	newUserValues(now: number = Date.now()): { isDemo?: boolean; paymentExpiresDate?: number } {
		return IS_CLOUD ? { isDemo: true, paymentExpiresDate: now + DEMO_DAYS * DAY_MS } : {};
	}

	/** Whether new sessions of [userId] have to be marked as {@link Session.paymentExpired} */
	async isPaymentExpired(userId: number, now: number = Date.now()): Promise<boolean> {
		if(!IS_CLOUD) {
			return false;
		}
		const user = await this.db
			.selectFrom("User")
			.select("paymentExpiresDate")
			.where("userId", "=", userId)
			.executeTakeFirst();
		return (user?.paymentExpiresDate ?? 0) < now;
	}

	/** Whether new sessions of [userId] have to be marked as {@link Session.hasTeamPayment} */
	async hasTeamPayment(userId: number): Promise<boolean> {
		const team = await this.db
			.selectFrom("TeamPermissions")
			.innerJoin("Teams", "Teams.teamId", "TeamPermissions.teamId")
			.select("Teams.hasTeamPayment")
			.where("TeamPermissions.userId", "=", userId)
			.executeTakeFirst();
		return !!team?.hasTeamPayment;
	}
	
	/** Sets {@link Session.hasTeamPayment} of all sessions of the members of [teamId] */
	async setTeamPaymentOfMembers(trx: Transaction<KyselyDatabase>, teamId: number, hasTeamPayment: boolean): Promise<void> {
		await trx
			.updateTable("Session")
			.set({ hasTeamPayment })
			.where("userId", "in", (eb) => eb
				.selectFrom("TeamPermissions")
				.select("userId")
				.where("teamId", "=", teamId)
			).execute();
	}
	
	/** Sets {@link Session.hasTeamPayment} of all sessions of [userId] (e.g. after joining or leaving a team) */
	async setTeamPaymentOfUser(trx: Transaction<KyselyDatabase>, userId: number, hasTeamPayment: boolean): Promise<void> {
		await trx
			.updateTable("Session")
			.set({ hasTeamPayment })
			.where("userId", "=", userId)
			.execute();
	}
	
	/**
	 * Sets User.purchaseId of [userId] to [purchaseId] (a RevenueCat app user id of a client) and saves [shop].
	 * If another user had [purchaseId], it is removed from that user.
	 * Refused if a team uses [purchaseId], unless [userId] set it for that team (see Team.purchaseIdOwner): otherwise,
	 * members could take the subscription that the team gave them.
	 * Increments Session.purchaseIdVersion of every user whose purchaseId changed.
	 * On cloud servers, the other user keeps the cloud sync only until the next {@link checkPayments}, and the
	 * subscription of [userId] is checked right away (see {@link checkSubscription}).
	 */
	async setUserPurchaseId(userId: number, purchaseIdParam?: unknown, shopParam?: unknown): Promise<PaymentResponseData> {
		const parsed = parsePurchaseId(purchaseIdParam, shopParam);
		if(!parsed) {
			return { success: false, message: "errorInvalidInput" };
		}
		const { purchaseId, shop } = parsed;
		const result = await this.db.transaction().execute(async (trx): Promise<ServerResponse> => {
			const team = await trx
				.selectFrom("Teams")
				.select("purchaseIdOwner")
				.where("purchaseId", "=", purchaseId)
				.executeTakeFirst();
			if(team && team.purchaseIdOwner !== userId) {
				return { success: false, message: "purchaseIdUsedByTeam" };
			}
			
			const previousUser = await trx
				.selectFrom("User")
				.select("userId")
				.where("purchaseId", "=", purchaseId)
				.where("userId", "!=", userId)
				.executeTakeFirst();
			if(previousUser) {
				await trx.updateTable("User")
					.set({ purchaseId: null })
					.where("userId", "=", previousUser.userId)
					.execute();
				if(IS_CLOUD) {
					// The paid period belongs to the subscription, which was moved. Demo periods are kept
					const now = Date.now();
					await trx.updateTable("User")
						.set({ paymentExpiresDate: now })
						.where("userId", "=", previousUser.userId)
						.where("isDemo", "=", false)
						.where("paymentExpiresDate", ">", now)
						.execute();
				}
				await this.incrementPurchaseIdVersion(trx, previousUser.userId);
			}
			
			const user = await trx
				.selectFrom("User")
				.select("purchaseId")
				.where("userId", "=", userId)
				.executeTakeFirstOrThrow();
			await trx.updateTable("User").set({ purchaseId, shop }).where("userId", "=", userId).execute();
			if(user.purchaseId !== purchaseId) {
				await this.incrementPurchaseIdVersion(trx, userId);
			}
			return { success: true };
		});
		if(!result.success || !IS_CLOUD) {
			return result;
		}
		const checkedUser = await this.db
			.selectFrom("User")
			.select(CHECKED_USER_COLUMNS)
			.where("userId", "=", userId)
			.executeTakeFirstOrThrow();
		try {
			return { success: true, data: await this.checkSubscription(checkedUser, Date.now()) };
		}
		catch(e) {
			// The purchase id is saved. The client can try again, which only repeats the check
			this.logger.error(`Could not check the subscription of user ${userId}: ${e}`);
			return { success: false, message: "errorPaymentCheckFailed" };
		}
	}
	
	/**
	 * Sets Team.purchaseId of [teamId] to [purchaseId] (a RevenueCat app user id of a client), with [userId] as
	 * Team.purchaseIdOwner, and saves [shop]. Only for admins, which the caller has to check.
	 * Refused if another team uses [purchaseId]. Its owner would have to be [userId] to take it, but owners are always
	 * members of the team (see TeamService.removeMember) and users are only part of one team.
	 * Increments Session.purchaseIdVersion of all members if the purchaseId changed.
	 * On cloud servers, the subscription is checked right away (see {@link checkTeamSubscription}).
	 */
	async setTeamPurchaseId(teamId: number, userId: number, purchaseIdParam?: unknown, shopParam?: unknown): Promise<TeamPaymentResponseData> {
		const parsed = parsePurchaseId(purchaseIdParam, shopParam);
		if(!parsed) {
			return { success: false, message: "errorInvalidInput" };
		}
		const { purchaseId, shop } = parsed;
		const result = await this.db.transaction().execute(async (trx): Promise<ServerResponse> => {
			const otherTeam = await trx
				.selectFrom("Teams")
				.select("teamId")
				.where("purchaseId", "=", purchaseId)
				.where("teamId", "!=", teamId)
				.executeTakeFirst();
			if(otherTeam) {
				return { success: false, message: "purchaseIdUsedByTeam" };
			}
			
			const team = await trx
				.selectFrom("Teams")
				.select("purchaseId")
				.where("teamId", "=", teamId)
				.executeTakeFirstOrThrow();
			if(team.purchaseId !== purchaseId) {
				await trx.updateTable("Teams")
					.set({ purchaseId, purchaseIdOwner: userId, shop })
					.where("teamId", "=", teamId)
					.execute();
				await this.incrementPurchaseIdVersionOfTeam(trx, teamId);
			}
			return { success: true };
		});
		if(!result.success || !IS_CLOUD) {
			return result;
		}
		const team = await this.db
			.selectFrom("Teams")
			.select(CHECKED_TEAM_COLUMNS)
			.where("teamId", "=", teamId)
			.executeTakeFirstOrThrow();
		try {
			return { success: true, data: await this.checkTeamSubscription(team, Date.now()) };
		}
		catch(e) {
			// The purchase id is saved. The client can try again, which only repeats the check
			this.logger.error(`Could not check the subscription of team ${teamId}: ${e}`);
			return { success: false, message: "errorPaymentCheckFailed" };
		}
	}
	
	/**
	 * Removes Team.purchaseId of [teamId] (when its owner leaves the team) together with the team subscription, which
	 * was bought for that purchaseId. Increments Session.purchaseIdVersion of all members.
	 * The sessions of the members have to be updated afterward (see {@link setTeamPaymentOfMembers}).
	 */
	async removeTeamPurchaseId(trx: Transaction<KyselyDatabase>, teamId: number): Promise<void> {
		await trx.updateTable("Teams")
			.set({ purchaseId: null, purchaseIdOwner: null, hasTeamPayment: false, paymentExpiresDate: 0, memberLimit: null })
			.where("teamId", "=", teamId)
			.execute();
		await this.incrementPurchaseIdVersionOfTeam(trx, teamId);
	}
	
	/** User.purchaseId of the user of [scope] and Team.purchaseId of its team */
	async getPurchaseIds(scope: UserScope): Promise<PurchaseIdsResponse> {
		const user = await this.db
			.selectFrom("User")
			.select("purchaseId")
			.where("userId", "=", scope.userId)
			.executeTakeFirst();
		const team = scope.teamId === null ? undefined : await this.db
			.selectFrom("Teams")
			.select("purchaseId")
			.where("teamId", "=", scope.teamId)
			.executeTakeFirst();
		return { success: true, data: { user: user?.purchaseId ?? null, team: team?.purchaseId ?? null } };
	}
	
	/** Increments Session.purchaseIdVersion of all sessions of the members of [teamId] (see {@link incrementPurchaseIdVersion}) */
	async incrementPurchaseIdVersionOfTeam(trx: Transaction<KyselyDatabase>, teamId: number): Promise<void> {
		await trx
			.updateTable("Session")
			.set((eb) => ({ purchaseIdVersion: eb("purchaseIdVersion", "+", 1) }))
			.where("userId", "in", (eb) => eb
				.selectFrom("TeamPermissions")
				.select("userId")
				.where("teamId", "=", teamId)
			).execute();
	}
	
	/** Increments Session.purchaseIdVersion of all sessions of [userId], so that its clients load the purchase ids again */
	async incrementPurchaseIdVersion(trx: Transaction<KyselyDatabase>, userId: number): Promise<void> {
		await trx
			.updateTable("Session")
			.set((eb) => ({ purchaseIdVersion: eb("purchaseIdVersion", "+", 1) }))
			.where("userId", "=", userId)
			.execute();
	}
	
	/**
	 * Locks the sessions of users whose demo period ended and checks the subscriptions of users whose subscription
	 * expired (and were not checked yet).
	 */
	@Cron(CronExpression.EVERY_DAY_AT_MIDNIGHT)
	async checkPayments(now: number = Date.now()): Promise<void> {
		if(!IS_CLOUD) {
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
			.select(CHECKED_USER_COLUMNS)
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
		
		const teams = await this.db
			.selectFrom("Teams")
			.select(CHECKED_TEAM_COLUMNS)
			// Teams with a member limit can be locked because they have too many members, but their subscription still
			// has to be renewed, so they are unlocked again when members leave (see updateTeamPayment)
			.where((eb) => eb.or([eb("hasTeamPayment", "=", true), eb("memberLimit", "is not", null)]))
			.where("paymentExpiresDate", "<", now)
			.execute();
		for(const team of teams) {
			try {
				await this.checkTeamSubscription(team, now);
			}
			catch(e) {
				// Probably a network problem. The team is checked again tomorrow
				this.logger.error(`Could not check the subscription of team ${team.teamId}: ${e}`);
			}
		}
	}

	/**
	 * Updates {@link Team.paymentExpiresDate}, {@link Team.memberLimit} and {@link Team.hasTeamPayment} of [team] (and the
	 * sessions of its members) depending on the team subscription of its purchase id. pro_team_unlimited is preferred over
	 * pro_team_5 if both are active. A paid period that did not end yet is kept (with its member limit).
	 */
	private async checkTeamSubscription(team: CheckedTeam, now: number): Promise<{ hasTeamPayment: boolean, paymentExpiresDate: number, memberLimit: number | null }> {
		let unlimitedExpiration: number | undefined;
		let team5Expiration: number | undefined;
		if(team.purchaseId !== null) {
			if(!this.revenueCat.hasApiKey(team.shop)) {
				// Locking teams because of a configuration error would be worse than giving them more time
				this.logger.error(`No RevenueCat API key for shop "${team.shop}" of team ${team.teamId}`);
				// noinspection PointlessBooleanExpressionJS: Sqlite returns numbers instead of boolean
				return { hasTeamPayment: !!team.hasTeamPayment, paymentExpiresDate: team.paymentExpiresDate, memberLimit: team.memberLimit };
			}
			if(!REVENUE_CAT_ENTITLEMENT_PRO_TEAM_UNLIMITED && !REVENUE_CAT_ENTITLEMENT_PRO_TEAM_5) {
				throw new Error("The team entitlements are not configured");
			}
			// Outside the transaction, so the database is not blocked while waiting for RevenueCat
			[unlimitedExpiration, team5Expiration] = await this.revenueCat.loadExpirations(
				team.purchaseId,
				team.shop,
				[REVENUE_CAT_ENTITLEMENT_PRO_TEAM_UNLIMITED, REVENUE_CAT_ENTITLEMENT_PRO_TEAM_5],
			);
		}
		let paymentExpiresDate = team.paymentExpiresDate;
		let memberLimit = team.memberLimit;
		if(unlimitedExpiration !== undefined && unlimitedExpiration >= now) {
			paymentExpiresDate = unlimitedExpiration;
			memberLimit = null;
		}
		else if(team5Expiration !== undefined && team5Expiration >= now) {
			paymentExpiresDate = team5Expiration;
			memberLimit = TEAM_5_MEMBER_LIMIT;
		}
		else if(paymentExpiresDate < now) {
			memberLimit = null;
		}
		const hasTeamPayment = await this.db.transaction().execute(async (trx) => {
			await trx
				.updateTable("Teams")
				.set({ paymentExpiresDate, memberLimit })
				.where("teamId", "=", team.teamId)
				.execute();
			return await this.updateTeamPayment(trx, team.teamId, now);
		});
		return { hasTeamPayment, paymentExpiresDate, memberLimit };
	}

	/**
	 * Sets {@link Team.hasTeamPayment} of [teamId] (and the sessions of its members) from its paid period and whether it
	 * has more members than its {@link Team.memberLimit}. Called after the subscription was checked and after the
	 * number of members changed. Returns the new value.
	 */
	async updateTeamPayment(trx: Transaction<KyselyDatabase>, teamId: number, now: number = Date.now()): Promise<boolean> {
		const team = await trx
			.selectFrom("Teams")
			.select(["hasTeamPayment", "paymentExpiresDate", "memberLimit"])
			.where("teamId", "=", teamId)
			.executeTakeFirstOrThrow();
		let hasTeamPayment = team.paymentExpiresDate >= now;
		if(hasTeamPayment && team.memberLimit !== null) {
			hasTeamPayment = await this.countMembers(trx, teamId) <= team.memberLimit;
		}
		// noinspection PointlessBooleanExpressionJS: Sqlite returns numbers instead of boolean
		if(hasTeamPayment !== !!team.hasTeamPayment) {
			await trx
				.updateTable("Teams")
				.set({ hasTeamPayment })
				.where("teamId", "=", teamId)
				.execute();
			await this.setTeamPaymentOfMembers(trx, teamId, hasTeamPayment);
		}
		return hasTeamPayment;
	}

	async countMembers(trx: Transaction<KyselyDatabase>, teamId: number): Promise<number> {
		const result = await trx
			.selectFrom("TeamPermissions")
			.select((eb) => eb.fn.countAll<number>().as("count"))
			.where("teamId", "=", teamId)
			.executeTakeFirstOrThrow();
		return Number(result.count);
	}
	
	/**
	 * Updates {@link User.paymentExpiresDate} and unlocks [user] if the subscription of its purchase id is active.
	 * Otherwise, locks [user] unless its demo period (or the paid period) did not end yet.
	 */
	private async checkSubscription(user: CheckedUser, now: number): Promise<{ isDemo: boolean, demoExpiresDate: number }> {
		let expiration: number | undefined;
		if(user.purchaseId !== null) {
			if(!this.revenueCat.hasApiKey(user.shop)) {
				// Locking users because of a configuration error would be worse than giving them more time
				this.logger.error(`No RevenueCat API key for shop "${user.shop}" of user ${user.userId}`);
				return { isDemo: user.isDemo, demoExpiresDate: user.isDemo ? user.paymentExpiresDate : 0 };
			}
			expiration = await this.revenueCat.loadExpiration(user.purchaseId, user.shop, REVENUE_CAT_ENTITLEMENT_CLOUD_SYNC);
		}
		if(expiration !== undefined && expiration >= now) {
			await this.db
				.updateTable("User")
				.set({paymentExpiresDate: expiration, isDemo: false, noPaymentSince: 0, warningEmailSent: null})
				.where("userId", "=", user.userId)
				.execute();
			await this.setPaymentExpired(user.userId, false);
			return { isDemo: false, demoExpiresDate: 0 };
		} else if(user.paymentExpiresDate < now) {
			await this.db
				.updateTable("User")
				.set({noPaymentSince: Date.now()})
				.where("userId", "=", user.userId)
				// Keeps the date of users that were locked before (see UserService.deleteInactiveUsers)
				.where("noPaymentSince", "=", 0)
				.execute();
			await this.setPaymentExpired(user.userId, true);
		}
		return { isDemo: user.isDemo, demoExpiresDate: user.isDemo ? user.paymentExpiresDate : 0 };
	}

	private async setPaymentExpired(userId: number, paymentExpired: boolean): Promise<void> {
		await this.db
			.updateTable("Session")
			.set({ paymentExpired })
			.where("userId", "=", userId)
			.execute();
		// Closes the event streams of the user if the payment expired
		await this.syncNotifier.revalidateUser(userId);
	}
}
