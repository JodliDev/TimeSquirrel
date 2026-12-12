import { Inject, Injectable, Logger } from "@nestjs/common";
import { Kysely } from "kysely";
import { KyselyDatabase } from "../database/definitions";
import {
	CLOUD_DOMAIN,
	getSyncAppUserId,
	getTeamAppUserId,
} from "./payment.service";
import { RateLimitService } from "./rate-limit.service";
import { isTeamAdmin, UserScope } from "../auth/scope";
import { ServerResponse } from "../ServerResponse";
import {
	CLOUD_URL,
	IS_CLOUD,
	REVENUE_CAT_ENTITLEMENT_CLOUD_SYNC,
	REVENUE_CAT_ENTITLEMENT_PRO_SYNC,
	REVENUE_CAT_ENTITLEMENT_PRO_TEAM,
} from "../environment";
import { RevenueCatService } from "./revenue-cat.service";

/** Entitlements that are bound to the domain of a server and therefore moved by a transfer */
const transferredEntitlements = () => [REVENUE_CAT_ENTITLEMENT_PRO_SYNC, REVENUE_CAT_ENTITLEMENT_CLOUD_SYNC, REVENUE_CAT_ENTITLEMENT_PRO_TEAM];
/** Endpoint of the cloud server that self-hosted servers forward transfers to */
const TRANSFER_FOR_SELF_HOSTED_PATH = "/api/payment/transferDomainForSelfHosted";

/** A host name with an optional port (see SyncState.generateSyncDomainString in the client) */
const MAX_DOMAIN_LENGTH = 260;
const MAX_PASSWORD_LENGTH = 200;
/** Transfers of one account (per old domain) and of all accounts together, since each one costs several RevenueCat requests */
const MAX_TRANSFERS_PER_ACCOUNT = 5;
const ACCOUNT_RATE_LIMIT_WINDOW_MS = 60 * 60 * 1000;
const MAX_TRANSFERS_TOTAL = 30;
const TOTAL_RATE_LIMIT_WINDOW_MS = 60 * 1000;

export interface TransferDomainRequest {
	oldDomain?: unknown;
	newDomain?: unknown;
	userId?: unknown;
	userPassword?: unknown;
	teamId?: unknown;
	teamPassword?: unknown;
}

export interface TransferDomainResponse extends ServerResponse {
	data?: {
		/** Which app user ids were transferred */
		transferred: ("sync" | "team")[];
	}
}

/** An app user id that is moved from the old to the new domain */
interface TransferPair {
	type: "sync" | "team";
	from: string;
	to: string;
}

/**
 * Moves the purchases of a self-hosted server to another domain (their app user ids contain the domain, see
 * {@link getSyncAppUserId}). Only the cloud server can do this, since it needs the secret key of the RevenueCat v2 API:
 * 1. A client calls {@link transferDomain} on its (self-hosted) server.
 * 2. The server forwards the request to {@link transferForSelfHosted} of the cloud server (`CLOUD_URL`) together with
 *    the passwords that the app user ids are derived from. The passwords never leave the server otherwise, so only the
 *    server itself can claim the purchases of its accounts.
 * 3. The cloud server moves the RevenueCat customers of the old app user ids to the new ones.
 */
@Injectable()
export class DomainTransferService {
	private readonly logger = new Logger(DomainTransferService.name);

	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;

	@Inject(RateLimitService)
	private readonly rateLimit: RateLimitService;

	@Inject(RevenueCatService)
	private readonly revenueCat: RevenueCatService;

	constructor(db: Kysely<KyselyDatabase>, rateLimit: RateLimitService, revenueCat: RevenueCatService) {
		this.db = db;
		this.rateLimit = rateLimit;
		this.revenueCat = revenueCat;
	}

	/**
	 * Called by clients of a self hosted server. Forwards the transfer of the purchases of the user of [scope] (and of its
	 * team if the user is a team admin) from [oldDomain] to [newDomain] to the cloud server and returns its response.
	 */
	async transferDomain(scope: UserScope, oldDomain: unknown, newDomain: unknown): Promise<ServerResponse> {
		if(IS_CLOUD) {
			return { success: false, message: "errorTransferDomainOnCloud" };
		}
		if(!CLOUD_URL) {
			this.logger.warn("CLOUD_URL is not set, so purchases cannot be transferred to another domain");
			return { success: false, message: "errorTransferDomainUnavailable" };
		}
		const domainError = validateDomains(oldDomain, newDomain);
		if(domainError) {
			return domainError;
		}

		const { userPassword } = await this.db
			.selectFrom("User")
			.select("userPassword")
			.where("userId", "=", scope.userId)
			.executeTakeFirstOrThrow();
		const request: TransferDomainRequest = { oldDomain, newDomain, userId: scope.userId, userPassword };
		// Only admins are allowed to move the team subscription. Other members only move their own purchases
		if(scope.teamId !== null && isTeamAdmin(scope)) {
			const { teamPassword } = await this.db
				.selectFrom("Teams")
				.select("teamPassword")
				.where("teamId", "=", scope.teamId)
				.executeTakeFirstOrThrow();
			request.teamId = scope.teamId;
			request.teamPassword = teamPassword;
		}

		const url = `${CLOUD_URL}${TRANSFER_FOR_SELF_HOSTED_PATH}`;
		const teamText = request.teamId === undefined ? "" : ` and team ${request.teamId}`;
		this.logger.log(`Calling ${url} to transfer the purchases of user ${scope.userId}${teamText} from "${oldDomain}" to "${newDomain}"`);
		try {
			const response = await fetch(url, {
				method: "POST",
				headers: { "Content-Type": "application/json" },
				body: JSON.stringify(request),
			});
			const body = await response.json();
			if(typeof body?.success !== "boolean") {
				throw new Error(`Unexpected response with status ${response.status}`);
			}
			return body as ServerResponse;
		}
		catch(e) {
			this.logger.error(`Could not transfer the purchases of user ${scope.userId}${teamText} via ${url}: ${e}`);
			return { success: false, message: "errorTransferDomainFailed" };
		}
	}

	/**
	 * Called by self-hosted servers (see {@link transferDomain}), only works on the cloud server.
	 * Moves the RevenueCat customers of the account (and team) of [request] from the old to the new domain.
	 * The entitlements are checked first, so nothing is transferred if any app user id refuses.
	 * App user ids without entitlements are skipped, so a transfer that failed halfway can be repeated.
	 */
	async transferForSelfHosted(request: TransferDomainRequest): Promise<TransferDomainResponse> {
		if(!IS_CLOUD) {
			return { success: false, message: "errorTransferDomainNotCloud" };
		}
		const { oldDomain, newDomain, userId, userPassword, teamId, teamPassword } = request;
		const domainError = validateDomains(oldDomain, newDomain);
		if(domainError) {
			return domainError;
		}
		if(!Number.isInteger(userId) || !isPassword(userPassword)) {
			return { success: false, message: "errorMissingData" };
		}
		const hasTeam = !!teamId;
		if(hasTeam && (!Number.isInteger(teamId) || !isPassword(teamPassword))) {
			return { success: false, message: "errorMissingData" };
		}
		if(!this.revenueCat.hasV2) {
			this.logger.error("REVENUE_CAT_V2_PROJECT_ID or REVENUE_CAT_V2_SECRET is not set, so domains cannot be transferred");
			return { success: false, message: "errorTransferDomainUnavailable" };
		}
		if(
			!(await this.rateLimit.consume("transferDomainTotal", "all", MAX_TRANSFERS_TOTAL, TOTAL_RATE_LIMIT_WINDOW_MS)) ||
			!(await this.rateLimit.consume("transferDomain", `${oldDomain}-${userId}`, MAX_TRANSFERS_PER_ACCOUNT, ACCOUNT_RATE_LIMIT_WINDOW_MS))
		) {
			return { success: false, message: "tooManyRequests" };
		}

		const pairs: TransferPair[] = [{
			type: "sync",
			from: getSyncAppUserId(oldDomain as string, userId as number, userPassword as string),
			to: getSyncAppUserId(newDomain as string, userId as number, userPassword as string),
		}];
		if(hasTeam) {
			pairs.push({
				type: "team",
				from: getTeamAppUserId(oldDomain as string, teamId as number, teamPassword as string),
				to: getTeamAppUserId(newDomain as string, teamId as number, teamPassword as string),
			});
		}

		const description = `user ${userId}${hasTeam ? ` and team ${teamId}` : ""} from "${oldDomain}" to "${newDomain}"`;
		try {
			const entitlementIds = await this.revenueCat.loadEntitlementIds(transferredEntitlements());
			if(!entitlementIds.size) {
				throw new Error("None of the transferred entitlements exists in RevenueCat");
			}
			const checked = await Promise.all(pairs.map(async (pair) => ({
				pair,
				from: await this.revenueCat.loadCustomerEntitlements(pair.from, entitlementIds),
				to: await this.revenueCat.loadCustomerEntitlements(pair.to, entitlementIds),
			})));
			const transfers = checked.filter(({ from }) => from.isActive);
			if(!transfers.length) {
				return { success: false, message: "errorNoSubscriptionToTransfer" };
			}
			if(transfers.some(({ to }) => to.isActive)) {
				return { success: false, message: "errorTargetHasSubscription" };
			}

			this.logger.log(`Transferring the purchases (${transfers.map(({ pair }) => pair.type).join(", ")}) of ${description}`);
			for(const { pair, to } of transfers) {
				if(!to.exists) {
					await this.revenueCat.createCustomer(pair.to);
				}
				await this.revenueCat.transfer(pair.from, pair.to);
			}
			return { success: true, data: { transferred: transfers.map(({ pair }) => pair.type) } };
		}
		catch(e) {
			this.logger.error(`Could not transfer the purchases of ${description}: ${e}`);
			return { success: false, message: "errorTransferDomainFailed" };
		}
	}
}

/** Returns an error if the domains of a transfer are invalid */
function validateDomains(oldDomain: unknown, newDomain: unknown): ServerResponse | undefined {
	if(!isDomain(oldDomain) || !isDomain(newDomain)) {
		return { success: false, message: "errorInvalidDomain" };
	}
	if(oldDomain === newDomain) {
		return { success: false, message: "errorSameDomain" };
	}
	return undefined;
}

/** Purchases of the cloud server are not bound to a domain, so the domain of its app user ids is never accepted */
function isDomain(domain: unknown): domain is string {
	return typeof domain === "string"
		&& domain.length > 0
		&& domain.length <= MAX_DOMAIN_LENGTH
		&& !/\s/.test(domain)
		&& domain.toLowerCase() !== CLOUD_DOMAIN;
}

function isPassword(password: unknown): password is string {
	return typeof password === "string" && password.length > 0 && password.length <= MAX_PASSWORD_LENGTH;
}
