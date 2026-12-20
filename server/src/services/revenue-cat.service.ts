import { Injectable } from "@nestjs/common";
import { SHOP_API_KEYS } from "../environment";

const V1_SUBSCRIBERS_URL = "https://api.revenuecat.com/v1/subscribers/";

/** Shops a subscription can be bought in (stored in User.shop and Teams.shop), each with its own v1 API key */
export type Shop = keyof typeof SHOP_API_KEYS;

/** Expiration of a subscription that never expires (lifetime purchase) */
export const LIFETIME_EXPIRATION = Number.MAX_SAFE_INTEGER;

export function isShop(shop: string | null | undefined): shop is Shop {
	return !!shop && Object.hasOwn(SHOP_API_KEYS, shop);
}

/**
 * Requests to the RevenueCat v1 API (with the public API key of a shop, see `SHOP_API_KEYS`) to check the subscriptions
 * of the cloud sync and teams. Only used on the cloud server.
 */
@Injectable()
export class RevenueCatService {
	/** Whether subscriptions of [shop] can be checked (it is known and its API key is set) */
	hasApiKey(shop: string | null): boolean {
		return isShop(shop) && !!SHOP_API_KEYS[shop];
	}

	/**
	 * Latest expiration (including grace periods) of [entitlement] of [appUserId], {@link LIFETIME_EXPIRATION} if it never
	 * expires and undefined if it was never bought. Uses the API key of [shop] (see {@link hasApiKey}).
	 * Throws if RevenueCat cannot be reached or responds with an error.
	 */
	async loadExpiration(appUserId: string, shop: string | null, entitlement: string | undefined): Promise<number | undefined> {
		if(!entitlement) {
			throw new Error("The entitlement is not configured");
		}
		const [expiration] = await this.loadExpirations(appUserId, shop, [entitlement]);
		return expiration;
	}

	/**
	 * Like {@link loadExpiration}, but for several [entitlements] with one request. The expirations are in the same order
	 * as [entitlements]. Entitlements that are not configured (undefined) are treated as never bought.
	 */
	async loadExpirations(appUserId: string, shop: string | null, entitlements: (string | undefined)[]): Promise<(number | undefined)[]> {
		const apiKey = isShop(shop) ? SHOP_API_KEYS[shop] : undefined;
		if(!apiKey) {
			throw new Error(`No RevenueCat API key for shop "${shop}"`);
		}
		const response = await fetch(`${V1_SUBSCRIBERS_URL}${encodeURIComponent(appUserId)}`, {
			method: "GET",
			headers: { Authorization: `Bearer ${apiKey}`, "Content-Type": "application/json" },
		});
		if(!response.ok) {
			throw new Error(`RevenueCat responded with status ${response.status}`);
		}
		const body = await response.json();
		return entitlements.map((entitlement) => {
			const found = entitlement ? body?.subscriber?.entitlements?.[entitlement] : undefined;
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
		});
	}
}
