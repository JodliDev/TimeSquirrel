import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import request from "supertest";
import { createSyncApp } from "./sync-app";
import { PaymentService } from "../src/services/payment.service";
import { LIFETIME_EXPIRATION } from "../src/services/revenue-cat.service";
import { SessionService } from "../src/services/session.service";

const DEMO_DAYS = 14;
const DAY_MS = 24 * 60 * 60 * 1000;
const ENTITLEMENT = "cloud_sync";

/** The purchase id that {@link setPaidUser} gives [userId] */
function purchaseIdOf(userId: number): string {
	return `Android-${userId}`;
}

/** RevenueCat URL of the purchase id of a user (see User.purchaseId) */
function subscriberUrl(userId: number): string {
	return `https://api.revenuecat.com/v1/subscribers/${encodeURIComponent(purchaseIdOf(userId))}`;
}

describe("Payment (e2e)", () => {
	const syncApp = createSyncApp();
	let fetchMock: ReturnType<typeof vi.fn>;

	/** Lets RevenueCat respond with [entitlements] for every app user id */
	function respondWith(entitlements: Record<string, unknown>, status: number = 200) {
		// A Response body can only be read once, so every call needs its own instance
		fetchMock.mockImplementation(async () => new Response(JSON.stringify({ subscriber: { entitlements } }), { status }));
	}

	function sync(userId: number, token: string, expectedStatus: number) {
		return syncApp.post("/api/sync", { userId, token, cursor: 0, updates: {}, deletions: [] }, expectedStatus);
	}

	async function createCalDavAuth(userId: number, token: string): Promise<string> {
		const body = await syncApp.post("/api/caldavSession/create", { userId, token, description: "caldav" });
		return `Basic ${Buffer.from(`${userId}:${body.data.token}`).toString("base64")}`;
	}

	function caldav(userId: number, auth: string) {
		return request(syncApp.app.getHttpServer()).propfind(`/caldav/cal/${userId}/`).set("Authorization", auth);
	}

	async function loadUser(userId: number) {
		return syncApp.db.selectFrom("User").selectAll().where("userId", "=", userId).executeTakeFirstOrThrow();
	}

	async function paymentExpiredOfSessions(userId: number): Promise<boolean[]> {
		const sessions = await syncApp.db.selectFrom("Session").select("paymentExpired").where("userId", "=", userId).execute();
		return sessions.map((session) => Number(session.paymentExpired) !== 0);
	}

	/** Turns [userId] into a user with a subscription in [shop] that expired [daysAgo] days ago */
	async function setPaidUser(userId: number, shop: string | null, daysAgo: number = 1, purchaseId: string | null = purchaseIdOf(userId)) {
		await syncApp.db.updateTable("User")
			.set({ isDemo: false, shop, paymentExpiresDate: Date.now() - daysAgo * DAY_MS, purchaseId })
			.where("userId", "=", userId)
			.execute();
	}

	const paymentService = () => syncApp.module.get(PaymentService);

	beforeEach(async () => {
		fetchMock = vi.fn();
		vi.stubGlobal("fetch", fetchMock);
		vi.stubEnv("IS_CLOUD", "true");
		vi.stubEnv("REVENUE_CAT_ENTITLEMENT_CLOUD_SYNC", ENTITLEMENT);
		vi.stubEnv("REVENUE_CAT_ANDROID", "goog_key");
		vi.stubEnv("REVENUE_CAT_IOS", "appl_key");
		vi.stubEnv("REVENUE_CAT_MACOS", "");
		await syncApp.init();
	});

	afterEach(async () => {
		await syncApp.close();
		vi.unstubAllEnvs();
		vi.unstubAllGlobals();
	});

	it("starts a demo period for new users on cloud servers", async () => {
		const before = Date.now();
		const { userId, token } = await syncApp.createUser();

		const user = await loadUser(userId);
		expect(Number(user.isDemo)).toBe(1);
		expect(user.paymentExpiresDate).toBeGreaterThanOrEqual(before + DEMO_DAYS * DAY_MS);
		expect(user.paymentExpiresDate).toBeLessThanOrEqual(Date.now() + DEMO_DAYS * DAY_MS);
		expect(user.shop).toBeNull();
		expect(await paymentExpiredOfSessions(userId)).toEqual([false]);
		await sync(userId, token, 201);
	});

	it("does nothing on self hosted servers", async () => {
		// The environment is read when the app is created
		await syncApp.close();
		vi.stubEnv("IS_CLOUD", "");
		await syncApp.init();
		const { userId, token } = await syncApp.createUser();

		const user = await loadUser(userId);
		expect(Number(user.isDemo)).toBe(1);
		expect(user.paymentExpiresDate).toBe(0);

		await paymentService().checkPayments();
		expect(await paymentExpiredOfSessions(userId)).toEqual([false]);
		expect(await syncApp.post("/api/user/setPurchaseId", { userId, token, purchaseId: "Android-abc", shop: "android" })).toEqual({
			success: true,
		});
		expect(fetchMock).not.toHaveBeenCalled();
		await sync(userId, token, 201);
	});

	it("locks sync and CalDAV once the demo period ended", async () => {
		const { userId, token } = await syncApp.createUser();
		const auth = await createCalDavAuth(userId, token);
		const other = await syncApp.createUser();
		await caldav(userId, auth).expect(207);

		await paymentService().checkPayments(Date.now() + 15 * DAY_MS);

		expect(await paymentExpiredOfSessions(userId)).toEqual([true, true]);
		expect(await paymentExpiredOfSessions(other.userId)).toEqual([true]);
		const body = await sync(userId, token, 402);
		expect(body).toEqual({ success: false, message: "errorPaymentExpired", data: { teamId: null, permissions: null } });
		await caldav(userId, auth).expect(401);
		// Other endpoints still work, e.g. to manage the devices
		await syncApp.post("/api/session/list", { userId, token });
		expect(fetchMock).not.toHaveBeenCalled();
	});

	it("keeps sessions of users in their demo period", async () => {
		const { userId, token } = await syncApp.createUser();
		await paymentService().checkPayments(Date.now() + 9 * DAY_MS);
		expect(await paymentExpiredOfSessions(userId)).toEqual([false]);
		await sync(userId, token, 201);
	});

	it("marks new sessions of users with expired payment", async () => {
		const { userId } = await syncApp.createUser();
		const sessionService = syncApp.module.get(SessionService);
		await syncApp.db.updateTable("User").set({ paymentExpiresDate: Date.now() - 1000 }).where("userId", "=", userId).execute();
		await sessionService.createSession(userId, "new", false);

		expect(await paymentExpiredOfSessions(userId)).toEqual([false, true]);
	});

	it("extends the payment and unlocks the sessions if the subscription was renewed", async () => {
		const { userId, token } = await syncApp.createUser();
		await setPaidUser(userId, "ios");
		await syncApp.db.updateTable("Session").set({ paymentExpired: true }).where("userId", "=", userId).execute();
		const renewed = new Date(Date.now() + 30 * DAY_MS);
		respondWith({ [ENTITLEMENT]: { expires_date: renewed.toISOString() }, other: { expires_date: null } });

		await paymentService().checkPayments();

		expect(fetchMock).toHaveBeenCalledTimes(1);
		const [url, init] = fetchMock.mock.calls[0];
		expect(url).toBe(subscriberUrl(userId));
		expect(init.headers.Authorization).toBe("Bearer appl_key");

		const user = await loadUser(userId);
		expect(user.paymentExpiresDate).toBe(renewed.getTime());
		expect(Number(user.isDemo)).toBe(0);
		expect(await paymentExpiredOfSessions(userId)).toEqual([false]);
		await sync(userId, token, 201);
	});

	it("uses the grace period and lifetime purchases", async () => {
		const grace = await syncApp.createUser();
		const lifetime = await syncApp.createUser();
		await setPaidUser(grace.userId, "android");
		await setPaidUser(lifetime.userId, "android");
		const graceEnd = new Date(Date.now() + 3 * DAY_MS);
		fetchMock.mockImplementation(async (url: string) => new Response(JSON.stringify({
			subscriber: {
				entitlements: {
					[ENTITLEMENT]: url === subscriberUrl(grace.userId)
						? { expires_date: new Date(Date.now() - DAY_MS).toISOString(), grace_period_expires_date: graceEnd.toISOString() }
						: { expires_date: null },
				},
			},
		})));

		await paymentService().checkPayments();

		expect((await loadUser(grace.userId)).paymentExpiresDate).toBe(graceEnd.getTime());
		expect((await loadUser(lifetime.userId)).paymentExpiresDate).toBe(LIFETIME_EXPIRATION);
		expect(fetchMock.mock.calls.every(([, init]) => init.headers.Authorization === "Bearer goog_key")).toBe(true);
	});

	it("marks users without active subscription as unpaid and locks their sessions", async () => {
		const expired = await syncApp.createUser();
		const missing = await syncApp.createUser();
		await setPaidUser(expired.userId, "android");
		await setPaidUser(missing.userId, "android");
		fetchMock.mockImplementation(async (url: string) => new Response(JSON.stringify({
			subscriber: {
				entitlements: url === subscriberUrl(expired.userId)
					? { [ENTITLEMENT]: { expires_date: new Date(Date.now() - DAY_MS).toISOString() } }
					: {},
			},
		})));
		const before = Date.now();

		await paymentService().checkPayments();

		for(const { userId, token } of [expired, missing]) {
			const user = await loadUser(userId);
			expect(Number(user.isDemo)).toBe(0);
			expect(user.noPaymentSince).toBeGreaterThanOrEqual(before);
			expect(await paymentExpiredOfSessions(userId)).toEqual([true]);
			await sync(userId, token, 402);
		}

		// Unpaid users are not checked again
		fetchMock.mockClear();
		await paymentService().checkPayments();
		expect(fetchMock).not.toHaveBeenCalled();
	});

	it("marks demo users as unpaid once and does not lock them again", async () => {
		const { userId } = await syncApp.createUser();
		const before = Date.now();
		await paymentService().checkPayments(Date.now() + 15 * DAY_MS);

		const noPaymentSince = (await loadUser(userId)).noPaymentSince;
		expect(noPaymentSince).toBeGreaterThanOrEqual(before);
		expect(await paymentExpiredOfSessions(userId)).toEqual([true]);

		await syncApp.db.updateTable("Session").set({ paymentExpired: false }).where("userId", "=", userId).execute();
		await paymentService().checkPayments(Date.now() + 12 * DAY_MS);
		expect((await loadUser(userId)).noPaymentSince).toBe(noPaymentSince);
		expect(await paymentExpiredOfSessions(userId)).toEqual([false]);
	});

	it("only checks paid users whose payment expired", async () => {
		const active = await syncApp.createUser();
		await setPaidUser(active.userId, "android", -5);
		await syncApp.createUser();

		await paymentService().checkPayments();
		expect(fetchMock).not.toHaveBeenCalled();
	});

	it("keeps users unchanged if their subscription cannot be checked", async () => {
		const unknownShop = await syncApp.createUser();
		const missingKey = await syncApp.createUser();
		const failing = await syncApp.createUser();
		await setPaidUser(unknownShop.userId, "unknown");
		await setPaidUser(missingKey.userId, "macos");
		await setPaidUser(failing.userId, "android");
		respondWith({}, 500);

		await paymentService().checkPayments();

		expect(fetchMock).toHaveBeenCalledTimes(1);
		for(const { userId } of [unknownShop, missingKey, failing]) {
			const user = await loadUser(userId);
			expect(Number(user.isDemo)).toBe(0);
			expect(user.noPaymentSince).toBe(0);
			expect(await paymentExpiredOfSessions(userId)).toEqual([false]);
		}
	});

	it("locks paid users without purchase id without asking RevenueCat", async () => {
		const { userId, token } = await syncApp.createUser();
		await setPaidUser(userId, "android", 1, null);

		await paymentService().checkPayments();

		expect(fetchMock).not.toHaveBeenCalled();
		expect(await paymentExpiredOfSessions(userId)).toEqual([true]);
		await sync(userId, token, 402);
	});

	describe("setPurchaseId", () => {
		function setPurchaseId(userId: number, token: string, purchaseId: string, shop?: string) {
			return syncApp.post("/api/user/setPurchaseId", { userId, token, purchaseId, shop });
		}

		it("rejects unknown shops", async () => {
			const { userId, token } = await syncApp.createUser();
			expect(await setPurchaseId(userId, token, "iOS-abc", "unknown")).toEqual({ success: false, message: "errorInvalidInput" });
			expect(await setPurchaseId(userId, token, "iOS-abc")).toEqual({ success: false, message: "errorInvalidInput" });
			expect((await loadUser(userId)).shop).toBeNull();
			expect(fetchMock).not.toHaveBeenCalled();
		});

		it("saves the shop and unlocks users with an expired demo after a purchase", async () => {
			const { userId, token } = await syncApp.createUser();
			await paymentService().checkPayments(Date.now() + 15 * DAY_MS);
			await sync(userId, token, 402);
			const renewed = new Date(Date.now() + 30 * DAY_MS);
			respondWith({ [ENTITLEMENT]: { expires_date: renewed.toISOString() } });

			expect(await setPurchaseId(userId, token, "iOS-abc", "ios")).toEqual({
				success: true,
				data: { isDemo: false, demoExpiresDate: 0 },
			});

			const [url, init] = fetchMock.mock.calls[0];
			expect(url).toBe("https://api.revenuecat.com/v1/subscribers/iOS-abc");
			expect(init.headers.Authorization).toBe("Bearer appl_key");
			const user = await loadUser(userId);
			expect(user.shop).toBe("ios");
			expect(user.paymentExpiresDate).toBe(renewed.getTime());
			expect(Number(user.isDemo)).toBe(0);
			expect(user.noPaymentSince).toBe(0);
			expect(await paymentExpiredOfSessions(userId)).toEqual([false]);
			await sync(userId, token, 201);
		});

		it("does not lock users in their demo period if no subscription was found", async () => {
			const { userId, token } = await syncApp.createUser();
			respondWith({});
			
			const response = await setPurchaseId(userId, token, "Android-abc", "android");
			expect(!!response.data.isDemo).toBe(true);
			expect(!!(await setPurchaseId(userId, token, "Android-abc", "android")).data.isDemo).toBe(true);
			const user = await loadUser(userId);
			expect(Number(user.isDemo)).toBe(1);
			expect(user.noPaymentSince).toBe(0);
			expect(await paymentExpiredOfSessions(userId)).toEqual([false]);
			await sync(userId, token, 201);
		});

		it("keeps the date of users that were locked before if no subscription was found", async () => {
			const { userId, token } = await syncApp.createUser();
			await syncApp.db.updateTable("User")
				.set({ paymentExpiresDate: Date.now() - DAY_MS, noPaymentSince: 1234 })
				.where("userId", "=", userId)
				.execute();
			respondWith({});

			await setPurchaseId(userId, token, "Android-abc", "android");

			expect((await loadUser(userId)).noPaymentSince).toBe(1234);
			expect(await paymentExpiredOfSessions(userId)).toEqual([true]);
		});

		it("reports failed checks and checks again when the same purchase id is sent again", async () => {
			const { userId, token } = await syncApp.createUser();
			respondWith({}, 500);

			expect(await setPurchaseId(userId, token, "Android-abc", "android")).toEqual({ success: false, message: "errorPaymentCheckFailed" });
			const user = await loadUser(userId);
			expect(user.shop).toBe("android");
			expect(user.purchaseId).toBe("Android-abc");
			expect(await paymentExpiredOfSessions(userId)).toEqual([false]);

			respondWith({ [ENTITLEMENT]: { expires_date: null } });
			expect((await setPurchaseId(userId, token, "Android-abc", "android")).success).toBe(true);
			expect((await loadUser(userId)).paymentExpiresDate).toBe(LIFETIME_EXPIRATION);
		});

		it("ends the paid period of the user that had the purchase id before", async () => {
			const previous = await syncApp.createUser();
			const next = await syncApp.createUser();
			await setPaidUser(previous.userId, "android", -30, "Android-abc");
			respondWith({ [ENTITLEMENT]: { expires_date: new Date(Date.now() + 30 * DAY_MS).toISOString() } });

			expect((await setPurchaseId(next.userId, next.token, "Android-abc", "android")).success).toBe(true);

			const previousUser = await loadUser(previous.userId);
			expect(previousUser.purchaseId).toBeNull();
			expect(previousUser.paymentExpiresDate).toBeLessThanOrEqual(Date.now());
			// Locked by the next check
			await sync(previous.userId, previous.token, 201);
			await paymentService().checkPayments();
			await sync(previous.userId, previous.token, 402);
			await sync(next.userId, next.token, 201);
		});

		it("keeps the demo period of the user that had the purchase id before", async () => {
			const previous = await syncApp.createUser();
			const next = await syncApp.createUser();
			await syncApp.db.updateTable("User").set({ purchaseId: "Android-abc" }).where("userId", "=", previous.userId).execute();
			const demoEnd = (await loadUser(previous.userId)).paymentExpiresDate;
			respondWith({});

			expect((await setPurchaseId(next.userId, next.token, "Android-abc", "android")).success).toBe(true);

			expect((await loadUser(previous.userId)).paymentExpiresDate).toBe(demoEnd);
		});
	});
});
