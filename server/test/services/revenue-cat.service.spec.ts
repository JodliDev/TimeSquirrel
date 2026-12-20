import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { LIFETIME_EXPIRATION, RevenueCatService } from "../../src/services/revenue-cat.service";

vi.mock("../../src/environment", () => ({
	SHOP_API_KEYS: { test: undefined, android: "goog_key", ios: "appl_key", macos: undefined, web: undefined },
}));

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
			expect(await service.loadExpirations("Sync-a/b", "ios", ["lifetime", undefined, "missing", "cloud"]))
				.toEqual([LIFETIME_EXPIRATION, undefined, undefined, Date.parse("2026-01-04T00:00:00Z")]);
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
});
