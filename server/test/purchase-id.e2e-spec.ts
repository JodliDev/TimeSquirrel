import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { createSyncApp } from "./sync-app";

type Member = { userId: number; token: string };

describe("Purchase ids of users (e2e)", () => {
	const syncApp = createSyncApp();
	const post = (path: string, body: object, expectedStatus?: number) => syncApp.post(path, body, expectedStatus);

	beforeEach(async () => {
		await syncApp.init();
	});

	afterEach(async () => {
		await syncApp.close();
	});

	async function createMember(): Promise<Member> {
		const { userId, token } = await syncApp.createUser();
		return { userId, token };
	}

	async function createTeam(admin: Member): Promise<number> {
		const res = await post("/api/team/createTeam", { ...admin, teamLabel: "Team" });
		expect(res.success).toBe(true);
		return res.data.teamId;
	}

	async function setPurchaseId(member: Member, purchaseId: unknown, shop: unknown = "web") {
		return post("/api/user/setPurchaseId", { ...member, purchaseId, shop });
	}

	async function getPurchaseIds(member: Member) {
		const res = await post("/api/user/getPurchaseIds", member);
		expect(res.success).toBe(true);
		return res.data;
	}

	async function purchaseIdVersion(member: Member): Promise<number> {
		const res = await post("/api/sync", { ...member, cursor: 0, updates: {}, deletions: [] });
		expect(res.success).toBe(true);
		return res.data.purchaseIdVersion;
	}

	async function storedUser(userId: number) {
		return syncApp.db.selectFrom("User").select(["purchaseId", "shop"]).where("userId", "=", userId).executeTakeFirstOrThrow();
	}

	it("saves the purchase id and shop and increments the version of all sessions of the user", async () => {
		const member = await createMember();
		expect(await purchaseIdVersion(member)).toBe(0);
		expect(await getPurchaseIds(member)).toEqual({ user: null, team: null });

		expect((await setPurchaseId(member, "Android-abc", "android")).success).toBe(true);

		expect(await storedUser(member.userId)).toEqual({ purchaseId: "Android-abc", shop: "android" });
		expect(await getPurchaseIds(member)).toEqual({ user: "Android-abc", team: null });
		expect(await purchaseIdVersion(member)).toBe(1);
		const versions = await syncApp.db.selectFrom("Session").select("purchaseIdVersion").where("userId", "=", member.userId).execute();
		expect(versions.every((session) => session.purchaseIdVersion === 1)).toBe(true);
	});

	it("does not increment the version if the purchase id did not change", async () => {
		const member = await createMember();
		expect((await setPurchaseId(member, "Android-abc", "android")).success).toBe(true);
		expect((await setPurchaseId(member, "Android-abc", "web")).success).toBe(true);

		expect(await purchaseIdVersion(member)).toBe(1);
		expect(await storedUser(member.userId)).toEqual({ purchaseId: "Android-abc", shop: "web" });
	});

	it("moves the purchase id from another user", async () => {
		const first = await createMember();
		const second = await createMember();
		expect((await setPurchaseId(first, "iOS-abc")).success).toBe(true);

		expect((await setPurchaseId(second, "iOS-abc")).success).toBe(true);

		expect((await storedUser(first.userId)).purchaseId).toBeNull();
		expect((await storedUser(second.userId)).purchaseId).toBe("iOS-abc");
		expect(await purchaseIdVersion(first)).toBe(2);
		expect(await purchaseIdVersion(second)).toBe(1);
	});

	it("returns the purchase id of the team", async () => {
		const admin = await createMember();
		const teamId = await createTeam(admin);
		await syncApp.db.updateTable("Teams").set({ purchaseId: "Web-team" }).where("teamId", "=", teamId).execute();

		expect(await getPurchaseIds(admin)).toEqual({ user: null, team: "Web-team" });
	});

	it("refuses purchase ids of teams unless the user set it for the team", async () => {
		const owner = await createMember();
		const other = await createMember();
		const teamId = await createTeam(owner);
		await syncApp.db.updateTable("Teams")
			.set({ purchaseId: "Web-team", purchaseIdOwner: owner.userId })
			.where("teamId", "=", teamId)
			.execute();

		const refused = await setPurchaseId(other, "Web-team");
		expect(refused).toEqual({ success: false, message: "purchaseIdUsedByTeam" });
		expect((await storedUser(other.userId)).purchaseId).toBeNull();
		expect(await purchaseIdVersion(other)).toBe(0);

		expect((await setPurchaseId(owner, "Web-team")).success).toBe(true);
		expect(await getPurchaseIds(owner)).toEqual({ user: "Web-team", team: "Web-team" });
	});

	it("rejects invalid purchase ids and unknown shops", async () => {
		const member = await createMember();
		expect(await setPurchaseId(member, "")).toEqual({ success: false, message: "errorInvalidInput" });
		expect(await setPurchaseId(member, 123)).toEqual({ success: false, message: "errorInvalidInput" });
		expect(await setPurchaseId(member, "x".repeat(101))).toEqual({ success: false, message: "errorInvalidInput" });
		expect(await setPurchaseId(member, "Web-abc", "unknown")).toEqual({ success: false, message: "errorInvalidInput" });
		expect(await setPurchaseId(member, "Web-abc", null)).toEqual({ success: false, message: "errorInvalidInput" });
		expect(await storedUser(member.userId)).toEqual({ purchaseId: null, shop: null });
	});

	it("is accessible for users whose payment expired", async () => {
		const member = await createMember();
		await syncApp.db.updateTable("Session").set({ paymentExpired: true }).where("userId", "=", member.userId).execute();

		expect((await setPurchaseId(member, "Web-abc")).success).toBe(true);
		expect(await getPurchaseIds(member)).toEqual({ user: "Web-abc", team: null });
	});

	it("rejects invalid sessions", async () => {
		const member = await createMember();
		await post("/api/user/setPurchaseId", { ...member, token: "wrong", purchaseId: "Web-abc", shop: "web" }, 401);
		await post("/api/user/getPurchaseIds", { ...member, token: "wrong" }, 401);
	});
});

describe("Purchase ids of teams (e2e)", () => {
	const syncApp = createSyncApp();
	const post = (path: string, body: object, expectedStatus?: number) => syncApp.post(path, body, expectedStatus);

	beforeEach(async () => {
		await syncApp.init();
	});

	afterEach(async () => {
		await syncApp.close();
	});

	async function createMember(): Promise<Member> {
		const { userId, token } = await syncApp.createUser();
		return { userId, token };
	}

	async function createTeam(admin: Member): Promise<number> {
		const res = await post("/api/team/createTeam", { ...admin, teamLabel: "Team" });
		expect(res.success).toBe(true);
		return res.data.teamId;
	}

	/** Lets [member] join the team of [admin] via a team join request */
	async function join(admin: Member, member: Member) {
		const { joinCode } = (await post("/api/team/request", member)).data;
		expect((await post("/api/team/search", { ...admin, joinCode })).success).toBe(true);
		expect((await post("/api/team/approve", { ...admin, joinCode })).success).toBe(true);
	}

	async function setTeamPurchaseId(member: Member, purchaseId: unknown, shop: unknown = "web") {
		return post("/api/team/setPurchaseId", { ...member, purchaseId, shop });
	}

	async function purchaseIdVersion(member: Member): Promise<number> {
		const session = await syncApp.db
			.selectFrom("Session")
			.select("purchaseIdVersion")
			.where("userId", "=", member.userId)
			.executeTakeFirstOrThrow();
		return session.purchaseIdVersion;
	}

	async function storedTeam(teamId: number) {
		return syncApp.db
			.selectFrom("Teams")
			.select(["purchaseId", "purchaseIdOwner", "shop"])
			.where("teamId", "=", teamId)
			.executeTakeFirstOrThrow();
	}

	/** A team of an admin with the purchase id `Web-team` and another member */
	async function createPaidTeam() {
		const admin = await createMember();
		const member = await createMember();
		const teamId = await createTeam(admin);
		await join(admin, member);
		expect((await setTeamPurchaseId(admin, "Web-team")).success).toBe(true);
		return { admin, member, teamId };
	}

	it("saves the purchase id with its owner and increments the version of all members", async () => {
		const { admin, member, teamId } = await createPaidTeam();

		expect(await storedTeam(teamId)).toEqual({ purchaseId: "Web-team", purchaseIdOwner: admin.userId, shop: "web" });
		expect(await purchaseIdVersion(admin)).toBe(1);
		expect(await purchaseIdVersion(member)).toBe(1);
		expect((await post("/api/user/getPurchaseIds", member)).data).toEqual({ user: null, team: "Web-team" });
	});

	it("only increments the version if the purchase id changed", async () => {
		const { admin, member, teamId } = await createPaidTeam();
		expect((await post("/api/team/setPermission", { ...admin, targetUserId: member.userId, permissions: { isAdmin: true } })).success).toBe(true);

		// Nothing changes, so the admin stays the owner
		expect((await setTeamPurchaseId(member, "Web-team", "ios")).success).toBe(true);

		expect(await storedTeam(teamId)).toEqual({ purchaseId: "Web-team", purchaseIdOwner: admin.userId, shop: "web" });
		expect(await purchaseIdVersion(admin)).toBe(1);

		expect((await setTeamPurchaseId(member, "iOS-other", "ios")).success).toBe(true);
		expect(await storedTeam(teamId)).toEqual({ purchaseId: "iOS-other", purchaseIdOwner: member.userId, shop: "ios" });
		expect(await purchaseIdVersion(admin)).toBe(2);
		expect(await purchaseIdVersion(member)).toBe(2);
	});

	it("is only allowed for admins", async () => {
		const { member, teamId } = await createPaidTeam();
		const outsider = await createMember();

		expect(await setTeamPurchaseId(member, "Web-other")).toEqual({ success: false, message: "errorNoPermission" });
		expect(await setTeamPurchaseId(outsider, "Web-other")).toEqual({ success: false, message: "errorNoPermission" });
		expect((await storedTeam(teamId)).purchaseId).toBe("Web-team");
	});

	it("refuses purchase ids of other teams and invalid values", async () => {
		const { teamId } = await createPaidTeam();
		const otherAdmin = await createMember();
		const otherTeamId = await createTeam(otherAdmin);

		expect(await setTeamPurchaseId(otherAdmin, "Web-team")).toEqual({ success: false, message: "purchaseIdUsedByTeam" });
		expect(await setTeamPurchaseId(otherAdmin, "")).toEqual({ success: false, message: "errorInvalidInput" });
		expect(await setTeamPurchaseId(otherAdmin, "Web-abc", "unknown")).toEqual({ success: false, message: "errorInvalidInput" });
		expect((await storedTeam(teamId)).purchaseId).toBe("Web-team");
		expect((await storedTeam(otherTeamId)).purchaseId).toBeNull();
	});

	it("increments the version of new members of teams with a purchase id", async () => {
		const { admin } = await createPaidTeam();
		const newMember = await createMember();
		await join(admin, newMember);
		expect(await purchaseIdVersion(newMember)).toBe(1);

		const otherAdmin = await createMember();
		const otherMember = await createMember();
		await createTeam(otherAdmin);
		await join(otherAdmin, otherMember);
		expect(await purchaseIdVersion(otherMember)).toBe(0);
	});

	it("removes the purchase id and the team subscription when its owner leaves", async () => {
		const { admin, member, teamId } = await createPaidTeam();
		const otherAdmin = await createMember();
		await join(admin, otherAdmin);
		expect((await post("/api/team/setPermission", { ...admin, targetUserId: otherAdmin.userId, permissions: { isAdmin: true } })).success).toBe(true);
		await syncApp.db.updateTable("Teams").set({ hasTeamPayment: true, paymentExpiresDate: Date.now() + 1000 }).where("teamId", "=", teamId).execute();
		await syncApp.db.updateTable("Session").set({ hasTeamPayment: true }).execute();

		expect((await post("/api/team/leaveTeam", admin)).success).toBe(true);

		const team = await syncApp.db.selectFrom("Teams").selectAll().where("teamId", "=", teamId).executeTakeFirstOrThrow();
		expect(team).toMatchObject({ purchaseId: null, purchaseIdOwner: null, hasTeamPayment: 0, paymentExpiresDate: 0 });
		expect(await purchaseIdVersion(admin)).toBe(2);
		expect(await purchaseIdVersion(member)).toBe(2);
		const sessions = await syncApp.db.selectFrom("Session").select("hasTeamPayment").execute();
		expect(sessions.every((session) => !session.hasTeamPayment)).toBe(true);
	});

	it("keeps the purchase id when other members leave", async () => {
		const { admin, member, teamId } = await createPaidTeam();

		expect((await post("/api/team/removeUser", { ...admin, targetUserId: member.userId })).success).toBe(true);

		expect(await storedTeam(teamId)).toEqual({ purchaseId: "Web-team", purchaseIdOwner: admin.userId, shop: "web" });
		expect(await purchaseIdVersion(member)).toBe(2);
		expect(await purchaseIdVersion(admin)).toBe(1);
	});
});
