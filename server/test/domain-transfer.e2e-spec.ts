import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import request from "supertest";
import { createSyncApp } from "./sync-app";
import { getSyncAppUserId, getTeamAppUserId } from "../src/services/payment.service";

const CLOUD_URL = "https://cloud.test";
const REVENUE_CAT_PROJECT = "https://api.revenuecat.com/v2/projects/proj1";
const OLD_DOMAIN = "old.example.com:8080";
const NEW_DOMAIN = "new.example.com";
const PRO_SYNC = "entl_pro_sync";
const PRO_TEAM = "entl_pro_team";
const OTHER = "entl_other";

interface Member {
	userId: number;
	token: string;
}

/**
 * Minimal RevenueCat v2 API: customers with their active entitlement ids.
 * Transfers to customers that do not exist fail, so the creation of the target customer is tested as well.
 */
class FakeRevenueCat {
	readonly customers = new Map<string, string[]>();
	readonly transfers: [string, string][] = [];

	async handle(url: URL, init: RequestInit): Promise<Response> {
		expect(new Headers(init.headers).get("Authorization")).toBe("Bearer sk_v2");
		const path = url.pathname.replace("/v2/projects/proj1", "");
		const body = init.body ? JSON.parse(init.body as string) : undefined;
		if(path === "/entitlements") {
			// Two pages, so that the pagination is used
			return url.searchParams.get("starting_after")
				? json({ items: [{ id: PRO_TEAM, lookup_key: "pro_team" }], next_page: null })
				: json({
					items: [{ id: PRO_SYNC, lookup_key: "pro_sync" }, { id: OTHER, lookup_key: "other" }],
					next_page: "/v2/projects/proj1/entitlements?starting_after=entl_other&limit=100",
				});
		}
		if(path === "/customers" && init.method === "POST") {
			this.customers.set(body.id, []);
			return json({ id: body.id }, 201);
		}
		const match = path.match(/^\/customers\/([^/]+)\/(active_entitlements|actions\/transfer)$/);
		const customerId = match && decodeURIComponent(match[1]);
		if(!customerId || !this.customers.has(customerId)) {
			return json({ type: "resource_missing" }, 404);
		}
		if(match[2] === "active_entitlements") {
			return json({ items: this.customers.get(customerId)!.map((id) => ({ entitlement_id: id, expires_at: null })), next_page: null });
		}
		if(!this.customers.has(body.target_customer_id)) {
			return json({ type: "resource_missing" }, 404);
		}
		this.transfers.push([customerId, body.target_customer_id]);
		this.customers.set(body.target_customer_id, this.customers.get(customerId)!);
		this.customers.set(customerId, []);
		return json({});
	}
}

function json(body: unknown, status: number = 200): Response {
	return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
}

describe("Domain transfer (e2e)", () => {
	/** The self hosted server that the client uses */
	const selfHosted = createSyncApp();
	/** The cloud server, which self hosted servers forward transfers to */
	const cloud = createSyncApp();
	let revenueCat: FakeRevenueCat;
	let fetchMock: ReturnType<typeof vi.fn>;

	/**
	 * Runs [action] as the cloud server. IS_CLOUD is read on every access in tests (see environment.setup.ts) and both
	 * servers run in the same process, so it is only set while the cloud server handles a request.
	 */
	async function asCloud<T>(action: () => Promise<T>): Promise<T> {
		vi.stubEnv("IS_CLOUD", "true");
		try {
			return await action();
		}
		finally {
			vi.stubEnv("IS_CLOUD", "false");
		}
	}

	async function createMember(): Promise<Member> {
		const { userId, token } = await selfHosted.createUser();
		return { userId, token };
	}

	async function createTeam(admin: Member): Promise<number> {
		const res = await selfHosted.post("/api/team/createTeam", { ...admin, teamLabel: "Team" });
		expect(res.success).toBe(true);
		return res.data.teamId;
	}

	async function join(admin: Member, member: Member) {
		const { joinCode } = (await selfHosted.post("/api/team/request", member)).data;
		expect((await selfHosted.post("/api/team/search", { ...admin, joinCode })).success).toBe(true);
		expect((await selfHosted.post("/api/team/approve", { ...admin, joinCode })).success).toBe(true);
	}

	/** App user ids of [member] (and [teamId]) on [domain], as the client generates them */
	async function appUserIds(member: Member, domain: string, teamId?: number) {
		const { userPassword } = await selfHosted.db.selectFrom("User").select("userPassword")
			.where("userId", "=", member.userId).executeTakeFirstOrThrow();
		const sync = getSyncAppUserId(domain, member.userId, userPassword);
		if(teamId === undefined) {
			return { sync, team: "" };
		}
		const { teamPassword } = await selfHosted.db.selectFrom("Teams").select("teamPassword")
			.where("teamId", "=", teamId).executeTakeFirstOrThrow();
		return { sync, team: getTeamAppUserId(domain, teamId, teamPassword) };
	}

	function transfer(member: Member, oldDomain: unknown = OLD_DOMAIN, newDomain: unknown = NEW_DOMAIN) {
		return selfHosted.post("/api/payment/transferDomain", { ...member, oldDomain, newDomain });
	}

	/** Bodies that the self hosted server sent to the cloud server */
	function forwardedRequests(): Record<string, unknown>[] {
		return fetchMock.mock.calls
			.filter(([url]) => String(url).startsWith(CLOUD_URL))
			.map(([, init]) => JSON.parse(init.body));
	}

	beforeEach(async () => {
		revenueCat = new FakeRevenueCat();
		fetchMock = vi.fn(async (input: string, init: RequestInit) => {
			const url = new URL(input);
			if(url.origin === CLOUD_URL) {
				const res = await asCloud(async () =>
					request(cloud.app.getHttpServer()).post(url.pathname).send(JSON.parse(init.body as string)));
				return json(res.body, res.status);
			}
			if(input.startsWith(REVENUE_CAT_PROJECT)) {
				return revenueCat.handle(url, init);
			}
			throw new Error(`Unexpected request to ${input}`);
		});
		vi.stubGlobal("fetch", fetchMock);
		vi.stubEnv("CLOUD_URL", `${CLOUD_URL}/`);
		vi.stubEnv("REVENUE_CAT_V2_PROJECT_ID", "proj1");
		vi.stubEnv("REVENUE_CAT_V2_SECRET", "sk_v2");
		vi.stubEnv("REVENUE_CAT_ENTITLEMENT_PRO_SYNC", "pro_sync");
		vi.stubEnv("REVENUE_CAT_ENTITLEMENT_CLOUD_SYNC", "cloud_sync");
		vi.stubEnv("REVENUE_CAT_ENTITLEMENT_PRO_TEAM", "pro_team");
		vi.stubEnv("IS_CLOUD", "false");
		await selfHosted.init();
		await cloud.init();
	});

	afterEach(async () => {
		await selfHosted.close();
		await cloud.close();
		vi.unstubAllEnvs();
		vi.unstubAllGlobals();
	});

	it("transfers the purchases of a team admin and its team", async () => {
		const admin = await createMember();
		const teamId = await createTeam(admin);
		const oldIds = await appUserIds(admin, OLD_DOMAIN, teamId);
		const newIds = await appUserIds(admin, NEW_DOMAIN, teamId);
		revenueCat.customers.set(oldIds.sync, [PRO_SYNC]);
		revenueCat.customers.set(oldIds.team, [PRO_TEAM]);

		const res = await transfer(admin);

		expect(res).toEqual({ success: true, data: { transferred: ["sync", "team"] } });
		expect(revenueCat.transfers).toEqual([[oldIds.sync, newIds.sync], [oldIds.team, newIds.team]]);
		expect(revenueCat.customers.get(newIds.sync)).toEqual([PRO_SYNC]);
		expect(revenueCat.customers.get(newIds.team)).toEqual([PRO_TEAM]);
		const [forwarded] = forwardedRequests();
		expect(forwarded).toMatchObject({ oldDomain: OLD_DOMAIN, newDomain: NEW_DOMAIN, userId: admin.userId, teamId });
		expect(forwarded.userPassword).toEqual(expect.any(String));
		expect(forwarded.teamPassword).toEqual(expect.any(String));
	});

	it("only transfers the own purchases of members that are no admin", async () => {
		const admin = await createMember();
		const member = await createMember();
		const teamId = await createTeam(admin);
		await join(admin, member);
		const oldIds = await appUserIds(member, OLD_DOMAIN, teamId);
		const newIds = await appUserIds(member, NEW_DOMAIN, teamId);
		revenueCat.customers.set(oldIds.sync, [PRO_SYNC]);
		revenueCat.customers.set(oldIds.team, [PRO_TEAM]);

		expect(await transfer(member)).toEqual({ success: true, data: { transferred: ["sync"] } });
		expect(revenueCat.transfers).toEqual([[oldIds.sync, newIds.sync]]);
		expect(revenueCat.customers.get(oldIds.team)).toEqual([PRO_TEAM]);
		expect(forwardedRequests()[0]).not.toHaveProperty("teamId");
		expect(forwardedRequests()[0]).not.toHaveProperty("teamPassword");
	});

	it("refuses if the old domain has no transferable purchases", async () => {
		const member = await createMember();
		const { sync } = await appUserIds(member, OLD_DOMAIN);
		revenueCat.customers.set(sync, [OTHER]);

		expect(await transfer(member)).toEqual({ success: false, message: "errorNoSubscriptionToTransfer" });
		expect(revenueCat.transfers).toEqual([]);
	});

	it("refuses if the new domain already has a purchase and transfers nothing", async () => {
		const admin = await createMember();
		const teamId = await createTeam(admin);
		const oldIds = await appUserIds(admin, OLD_DOMAIN, teamId);
		const newIds = await appUserIds(admin, NEW_DOMAIN, teamId);
		revenueCat.customers.set(oldIds.sync, [PRO_SYNC]);
		revenueCat.customers.set(oldIds.team, [PRO_TEAM]);
		revenueCat.customers.set(newIds.team, [PRO_TEAM]);

		expect(await transfer(admin)).toEqual({ success: false, message: "errorTargetHasSubscription" });
		expect(revenueCat.transfers).toEqual([]);
	});

	it("skips app user ids without purchases, so a transfer that failed halfway can be repeated", async () => {
		const admin = await createMember();
		const teamId = await createTeam(admin);
		const oldIds = await appUserIds(admin, OLD_DOMAIN, teamId);
		const newIds = await appUserIds(admin, NEW_DOMAIN, teamId);
		// The sync purchase was transferred already
		revenueCat.customers.set(oldIds.sync, []);
		revenueCat.customers.set(newIds.sync, [PRO_SYNC]);
		revenueCat.customers.set(oldIds.team, [PRO_TEAM]);

		expect(await transfer(admin)).toEqual({ success: true, data: { transferred: ["team"] } });
		expect(revenueCat.transfers).toEqual([[oldIds.team, newIds.team]]);
	});

	it("reports failed RevenueCat requests", async () => {
		const member = await createMember();
		const { sync } = await appUserIds(member, OLD_DOMAIN);
		revenueCat.customers.set(sync, [PRO_SYNC]);
		vi.spyOn(revenueCat, "handle").mockResolvedValue(json({}, 500));

		expect(await transfer(member)).toEqual({ success: false, message: "errorTransferDomainFailed" });
	});

	it("refuses invalid domains", async () => {
		const member = await createMember();
		expect((await transfer(member, OLD_DOMAIN, OLD_DOMAIN)).message).toBe("errorSameDomain");
		expect((await transfer(member, "cloud", NEW_DOMAIN)).message).toBe("errorInvalidDomain");
		expect((await transfer(member, OLD_DOMAIN, "Cloud")).message).toBe("errorInvalidDomain");
		expect((await transfer(member, "", NEW_DOMAIN)).message).toBe("errorInvalidDomain");
		expect((await transfer(member, "old domain", NEW_DOMAIN)).message).toBe("errorInvalidDomain");
		expect((await transfer(member, 5, NEW_DOMAIN)).message).toBe("errorInvalidDomain");
		expect(fetchMock).not.toHaveBeenCalled();
	});

	it("requires a valid session", async () => {
		const member = await createMember();
		await selfHosted.post("/api/payment/transferDomain", { ...member, token: "wrong", oldDomain: OLD_DOMAIN, newDomain: NEW_DOMAIN }, 401);
		expect(fetchMock).not.toHaveBeenCalled();
	});

	it("cannot be used by clients of the cloud server", async () => {
		const res = await asCloud(async () => {
			const { userId, token } = await cloud.createUser();
			return cloud.post("/api/payment/transferDomain", { userId, token, oldDomain: OLD_DOMAIN, newDomain: NEW_DOMAIN });
		});
		expect(res).toEqual({ success: false, message: "errorTransferDomainOnCloud" });
	});

	it("needs CLOUD_URL on self hosted servers", async () => {
		vi.stubEnv("CLOUD_URL", "");
		const member = await createMember();
		expect(await transfer(member)).toEqual({ success: false, message: "errorTransferDomainUnavailable" });
		expect(fetchMock).not.toHaveBeenCalled();
	});

	it("reports an unreachable cloud server", async () => {
		const member = await createMember();
		fetchMock.mockRejectedValue(new Error("offline"));
		expect(await transfer(member)).toEqual({ success: false, message: "errorTransferDomainFailed" });
	});

	it("only transfers on the cloud server", async () => {
		const res = await selfHosted.post("/api/payment/transferDomainForSelfHosted", {
			oldDomain: OLD_DOMAIN, newDomain: NEW_DOMAIN, userId: 1, userPassword: "secret",
		});
		expect(res).toEqual({ success: false, message: "errorTransferDomainNotCloud" });
	});

	it("needs the RevenueCat v2 API on the cloud server", async () => {
		vi.stubEnv("REVENUE_CAT_V2_SECRET", "");
		const member = await createMember();
		expect(await transfer(member)).toEqual({ success: false, message: "errorTransferDomainUnavailable" });
	});

	it("refuses incomplete requests on the cloud server", async () => {
		const post = (body: object) => asCloud(() =>
			cloud.post("/api/payment/transferDomainForSelfHosted", { oldDomain: OLD_DOMAIN, newDomain: NEW_DOMAIN, ...body }));
		expect((await post({ userId: 1 })).message).toBe("errorMissingData");
		expect((await post({ userId: "1", userPassword: "secret" })).message).toBe("errorMissingData");
		expect((await post({ userId: 1, userPassword: "secret", teamId: 2 })).message).toBe("errorMissingData");
		expect((await post({ userId: 1, userPassword: "secret", oldDomain: "cloud" })).message).toBe("errorInvalidDomain");
	});

	it("cannot claim purchases without the password of the account", async () => {
		const member = await createMember();
		const { sync } = await appUserIds(member, OLD_DOMAIN);
		revenueCat.customers.set(sync, [PRO_SYNC]);
		const res = await asCloud(() => cloud.post("/api/payment/transferDomainForSelfHosted", {
			oldDomain: OLD_DOMAIN, newDomain: NEW_DOMAIN, userId: member.userId, userPassword: "guessed",
		}));
		expect(res).toEqual({ success: false, message: "errorNoSubscriptionToTransfer" });
		expect(revenueCat.transfers).toEqual([]);
	});

	it("limits the transfers of an account", async () => {
		const member = await createMember();
		for(let i = 0; i < 5; ++i) {
			expect((await transfer(member)).message).toBe("errorNoSubscriptionToTransfer");
		}
		expect((await transfer(member)).message).toBe("tooManyRequests");
	});
});
