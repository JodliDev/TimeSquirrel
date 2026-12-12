import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { LIFETIME_EXPIRATION, RevenueCatService } from "../../src/services/revenue-cat.service";

vi.mock("../../src/environment", () => ({
	SHOP_API_KEYS: { test: undefined, android: "goog_key", ios: "appl_key", macos: undefined, web: undefined },
	REVENUE_CAT_V2_PROJECT_ID: "proj1",
	REVENUE_CAT_V2_SECRET: "sk_v2",
}));

const PROJECT = "https://api.revenuecat.com/v2/projects/proj1";

function json(body: unknown, status: number = 200): Response {
	return new Response(JSON.stringify(body), { status });
}

describe("RevenueCatService", () => {
	let fetchMock: ReturnType<typeof vi.fn>;
	let service: RevenueCatService;

	beforeEach(() => {
		fetchMock = vi.fn();
		vi.stubGlobal("fetch", fetchMock);
		service = new RevenueCatService();
	});

	afterEach(() => {
		vi.unstubAllGlobals();
	});

	describe("v1", () => {
		it("knows which shops have an API key", () => {
			expect(service.hasApiKey("android")).toBe(true);
			expect(service.hasApiKey("macos")).toBe(false);
			expect(service.hasApiKey("unknown")).toBe(false);
			expect(service.hasApiKey(null)).toBe(false);
		});

		it("loads the latest expiration of an entitlement with the key of the shop", async () => {
			// A Response body can only be read once, so every call needs its own instance
			fetchMock.mockImplementation(async () => json({ subscriber: { entitlements: {
				cloud: { expires_date: "2026-01-01T00:00:00Z", grace_period_expires_date: "2026-01-04T00:00:00Z" },
				lifetime: { expires_date: null },
			} } }));

			expect(await service.loadExpiration("Sync-a/b", "ios", "cloud")).toBe(Date.parse("2026-01-04T00:00:00Z"));
			expect(await service.loadExpiration("Sync-a/b", "ios", "lifetime")).toBe(LIFETIME_EXPIRATION);
			expect(await service.loadExpiration("Sync-a/b", "ios", "missing")).toBeUndefined();
			const [url, init] = fetchMock.mock.calls[0];
			expect(url).toBe("https://api.revenuecat.com/v1/subscribers/Sync-a%2Fb");
			expect(init.headers.Authorization).toBe("Bearer appl_key");
		});

		it("throws without API key, entitlement or successful response", async () => {
			await expect(service.loadExpiration("id", "macos", "cloud")).rejects.toThrow("No RevenueCat API key");
			await expect(service.loadExpiration("id", "ios", undefined)).rejects.toThrow("not configured");
			fetchMock.mockResolvedValue(json({}, 500));
			await expect(service.loadExpiration("id", "ios", "cloud")).rejects.toThrow("status 500");
		});
	});

	describe("v2", () => {
		it("maps lookup keys to entitlement ids across pages and loads them only once", async () => {
			fetchMock
				.mockResolvedValueOnce(json({
					items: [{ id: "entl_sync", lookup_key: "pro_sync" }],
					next_page: "/v2/projects/proj1/entitlements?starting_after=entl_sync",
				}))
				.mockResolvedValueOnce(json({ items: [{ id: "entl_team", lookup_key: "pro_team" }], next_page: null }));

			expect(await service.loadEntitlementIds(["pro_sync", "pro_team", "unknown", undefined])).toEqual(new Set(["entl_sync", "entl_team"]));
			expect(await service.loadEntitlementIds(["pro_team"])).toEqual(new Set(["entl_team"]));
			expect(fetchMock.mock.calls.map(([url]) => url)).toEqual([
				`${PROJECT}/entitlements?limit=100`,
				`${PROJECT}/entitlements?starting_after=entl_sync`,
			]);
			expect(fetchMock.mock.calls[0][1].headers.Authorization).toBe("Bearer sk_v2");
		});

		it("loads the entitlement ids again if loading failed", async () => {
			fetchMock.mockResolvedValueOnce(json({}, 503));
			await expect(service.loadEntitlementIds(["pro_sync"])).rejects.toThrow("status 503");
			fetchMock.mockResolvedValueOnce(json({ items: [{ id: "entl_sync", lookup_key: "pro_sync" }] }));
			expect(await service.loadEntitlementIds(["pro_sync"])).toEqual(new Set(["entl_sync"]));
		});

		it("checks the active entitlements of customers", async () => {
			const ids = new Set(["entl_sync"]);
			fetchMock.mockResolvedValueOnce(json({ type: "resource_missing" }, 404));
			expect(await service.loadCustomerEntitlements("Sync-x", ids)).toEqual({ exists: false, isActive: false });

			fetchMock.mockResolvedValueOnce(json({ items: [{ entitlement_id: "entl_other" }] }));
			expect(await service.loadCustomerEntitlements("Sync-x", ids)).toEqual({ exists: true, isActive: false });

			fetchMock
				.mockResolvedValueOnce(json({ items: [{ entitlement_id: "entl_other" }], next_page: "/v2/next" }))
				.mockResolvedValueOnce(json({ items: [{ entitlement_id: "entl_sync" }] }));
			expect(await service.loadCustomerEntitlements("Sync-x", ids)).toEqual({ exists: true, isActive: true });
			expect(fetchMock.mock.calls[0][0]).toBe(`${PROJECT}/customers/Sync-x/active_entitlements?limit=100`);
			expect(fetchMock.mock.calls[3][0]).toBe("https://api.revenuecat.com/v2/next");
		});

		it("creates customers and transfers purchases", async () => {
			fetchMock.mockImplementation(async () => json({}));
			await service.createCustomer("Sync-new");
			await service.transfer("Sync-old", "Sync-new");

			const requests = fetchMock.mock.calls.map(([url, init]) => [url, init.method, JSON.parse(init.body)]);
			expect(requests).toEqual([
				[`${PROJECT}/customers`, "POST", { id: "Sync-new" }],
				[`${PROJECT}/customers/Sync-old/actions/transfer`, "POST", { target_customer_id: "Sync-new" }],
			]);
		});
	});
});
