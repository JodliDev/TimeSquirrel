import { Injectable, Logger } from "@nestjs/common";
import { REVENUE_CAT_V2_PROJECT_ID, REVENUE_CAT_V2_SECRET, SHOP_API_KEYS } from "../environment";

const REVENUE_CAT_URL = "https://api.revenuecat.com";
const V1_SUBSCRIBERS_URL = `${REVENUE_CAT_URL}/v1/subscribers/`;
const V2_URL = `${REVENUE_CAT_URL}/v2`;

/** Shops a subscription can be bought in (stored in User.shop and Teams.shop), each with its own v1 API key */
export type Shop = keyof typeof SHOP_API_KEYS;

/** Expiration of a subscription that never expires (lifetime purchase) */
export const LIFETIME_EXPIRATION = Number.MAX_SAFE_INTEGER;

export function isShop(shop: string | null | undefined): shop is Shop {
	return !!shop && Object.hasOwn(SHOP_API_KEYS, shop);
}

export interface CustomerEntitlements {
	/** Whether RevenueCat knows the customer */
	exists: boolean;
	/** Whether the customer has one of the requested entitlements */
	isActive: boolean;
}

/**
 * Requests to RevenueCat. Only used on the cloud server.
 * - v1 (with the public API key of a shop, see `SHOP_API_KEYS`): checking the subscriptions of the cloud sync and teams.
 * - v2 (with the secret key, `REVENUE_CAT_V2_SECRET`): moving purchases between customers (see DomainTransferService).
 *
 * All methods throw if RevenueCat cannot be reached or responds with an error.
 */
@Injectable()
export class RevenueCatService {
	private readonly logger = new Logger(RevenueCatService.name);

	/** Entitlement ids of the project by their lookup key (the v2 API only uses the ids). Loaded once */
	private entitlementIdsByKey?: Promise<Map<string, string>>;

	// --- v1 ---

	/** Whether subscriptions of [shop] can be checked (it is known and its API key is set) */
	hasApiKey(shop: string | null): boolean {
		return isShop(shop) && !!SHOP_API_KEYS[shop];
	}

	/**
	 * Latest expiration (including grace periods) of [entitlement] of [appUserId], {@link LIFETIME_EXPIRATION} if it never
	 * expires and undefined if it was never bought. Uses the API key of [shop] (see {@link hasApiKey}).
	 */
	async loadExpiration(appUserId: string, shop: string | null, entitlement: string | undefined): Promise<number | undefined> {
		if(!entitlement) {
			throw new Error("The entitlement is not configured");
		}
		const apiKey = isShop(shop) ? SHOP_API_KEYS[shop] : undefined;
		if(!apiKey) {
			throw new Error(`No RevenueCat API key for shop "${shop}"`);
		}
		const body = await this.request("GET", `${V1_SUBSCRIBERS_URL}${encodeURIComponent(appUserId)}`, apiKey);
		const found = body?.subscriber?.entitlements?.[entitlement];
		if(!found) {
			return undefined;
		}
		if(found.expires_date === null) {
			return LIFETIME_EXPIRATION;
		}
		const dates = [found.expires_date, found.grace_period_expires_date]
			.filter((date): date is string => typeof date === "string")
			.map((date) => Date.parse(date))
			.filter((date) => !Number.isNaN(date));
		return dates.length ? Math.max(...dates) : undefined;
	}

	// --- v2 ---

	/** Whether the v2 API can be used (`REVENUE_CAT_V2_PROJECT_ID` and `REVENUE_CAT_V2_SECRET` are set) */
	get hasV2(): boolean {
		return !!REVENUE_CAT_V2_PROJECT_ID && !!REVENUE_CAT_V2_SECRET;
	}

	/** Ids of the entitlements with the lookup keys [lookupKeys]. Unknown keys are skipped with a warning */
	async loadEntitlementIds(lookupKeys: (string | undefined)[]): Promise<Set<string>> {
		if(!this.entitlementIdsByKey) {
			this.entitlementIdsByKey = this.loadAllEntitlementIds();
			// Loaded again next time if it failed (e.g. because of a network problem)
			this.entitlementIdsByKey.catch(() => this.entitlementIdsByKey = undefined);
		}
		const idsByKey = await this.entitlementIdsByKey;
		const ids = new Set<string>();
		for(const key of lookupKeys) {
			const id = key && idsByKey.get(key);
			if(id) {
				ids.add(id);
			}
			else {
				this.logger.warn(`The entitlement "${key}" does not exist in RevenueCat`);
			}
		}
		return ids;
	}

	/** Whether [appUserId] exists and has one of [entitlementIds] */
	async loadCustomerEntitlements(appUserId: string, entitlementIds: Set<string>): Promise<CustomerEntitlements> {
		let url: string | undefined = `${this.customerUrl(appUserId)}/active_entitlements?limit=100`;
		while(url) {
			const body = await this.requestV2("GET", url, undefined, true);
			if(body === undefined) {
				return { exists: false, isActive: false };
			}
			if((body.items ?? []).some((item: { entitlement_id?: string }) => entitlementIds.has(item.entitlement_id ?? ""))) {
				return { exists: true, isActive: true };
			}
			url = nextPage(body);
		}
		return { exists: true, isActive: false };
	}

	async createCustomer(appUserId: string): Promise<void> {
		await this.requestV2("POST", `${this.projectUrl()}/customers`, { id: appUserId });
	}

	/** Moves the subscriptions and one-time purchases of [fromAppUserId] to [toAppUserId] */
	async transfer(fromAppUserId: string, toAppUserId: string): Promise<void> {
		await this.requestV2("POST", `${this.customerUrl(fromAppUserId)}/actions/transfer`, { target_customer_id: toAppUserId });
	}

	private async loadAllEntitlementIds(): Promise<Map<string, string>> {
		const idsByKey = new Map<string, string>();
		let url: string | undefined = `${this.projectUrl()}/entitlements?limit=100`;
		while(url) {
			const body = await this.requestV2("GET", url);
			for(const item of body.items ?? []) {
				idsByKey.set(item.lookup_key, item.id);
			}
			url = nextPage(body);
		}
		return idsByKey;
	}

	private projectUrl(): string {
		if(!REVENUE_CAT_V2_PROJECT_ID) {
			throw new Error("REVENUE_CAT_V2_PROJECT_ID is not set");
		}
		return `${V2_URL}/projects/${encodeURIComponent(REVENUE_CAT_V2_PROJECT_ID)}`;
	}

	private customerUrl(appUserId: string): string {
		return `${this.projectUrl()}/customers/${encodeURIComponent(appUserId)}`;
	}

	// eslint-disable-next-line @typescript-eslint/no-explicit-any
	private requestV2(method: "GET" | "POST", url: string, body?: object, allowNotFound: boolean = false): Promise<any> {
		if(!REVENUE_CAT_V2_SECRET) {
			throw new Error("REVENUE_CAT_V2_SECRET is not set");
		}
		return this.request(method, url, REVENUE_CAT_V2_SECRET, body, allowNotFound);
	}

	/** Returns the parsed body, or undefined if [allowNotFound] and RevenueCat responded with 404 */
	// eslint-disable-next-line @typescript-eslint/no-explicit-any
	private async request(method: "GET" | "POST", url: string, key: string, body?: object, allowNotFound: boolean = false): Promise<any> {
		const response = await fetch(url, {
			method,
			headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
			body: body === undefined ? undefined : JSON.stringify(body),
		});
		if(allowNotFound && response.status === 404) {
			return undefined;
		}
		if(!response.ok) {
			throw new Error(`RevenueCat responded to ${method} ${new URL(url).pathname} with status ${response.status}`);
		}
		return response.json();
	}
}

/** Absolute url of the next page of a v2 list response (RevenueCat returns it relative to the host) */
function nextPage(body: { next_page?: string | null }): string | undefined {
	if(!body.next_page) {
		return undefined;
	}
	return body.next_page.startsWith("/") ? new URL(body.next_page, REVENUE_CAT_URL).toString() : body.next_page;
}
