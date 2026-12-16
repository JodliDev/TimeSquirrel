import { describe, it, expect, beforeEach, afterEach } from "vitest";
import { createSyncApp } from "./sync-app";
import { Kysely } from "kysely";
import { KyselyDatabase } from "../src/database/definitions";
import { hashSecret } from "../src/hash";

describe("UserController saveSyncEmail (e2e)", () => {
	const syncApp = createSyncApp();
	let db: Kysely<KyselyDatabase>;
	
	beforeEach(async () => {
		await syncApp.init();
		db = syncApp.db;
	});
	
	afterEach(async () => {
		await syncApp.close();
	});
	
	async function getEmail(userId: number) {
		const user = await db.selectFrom("User").select("email").where("userId", "=", userId).executeTakeFirst();
		return user?.email;
	}
	
	it("stores and removes the email of the user", async () => {
		const { userId, token } = await syncApp.createUser();
		
		const saved = await syncApp.post("/api/user/saveSyncEmail", { userId, token, email: ` test-${Date.now()}@example.com ` });
		expect(saved.success).toBe(true);
		expect(await getEmail(userId)).toMatch(/^test-\d+@example\.com$/);
		
		const removed = await syncApp.post("/api/user/saveSyncEmail", { userId, token, email: "" });
		expect(removed.success).toBe(true);
		expect(await getEmail(userId)).toBeNull();
	});
	
	it("rejects invalid credentials", async () => {
		const { userId } = await syncApp.createUser();
		const res = await syncApp.post("/api/user/saveSyncEmail", { userId, token: "wrong", email: "test@example.com" }, 401);
		expect(res.success).toBe(false);
		expect(res.message).toBe("errorNoPermission");
		expect(await getEmail(userId)).toBeNull();
	});
	
	it("rejects invalid email addresses", async () => {
		const { userId, token } = await syncApp.createUser();
		const res = await syncApp.post("/api/user/saveSyncEmail", { userId, token, email: "not an email" });
		expect(res.success).toBe(false);
		expect(res.message).toBe("emailInvalid");
	});
	
	it("rejects email addresses of other users", async () => {
		const first = await syncApp.createUser();
		const second = await syncApp.createUser();
		const email = `taken-${Date.now()}@example.com`;
		expect((await syncApp.post("/api/user/saveSyncEmail", { ...first, email })).success).toBe(true);
		
		const res = await syncApp.post("/api/user/saveSyncEmail", { ...second, email: email.toUpperCase() });
		expect(res.success).toBe(false);
		expect(res.message).toBe("emailAlreadyExists");
		expect(await getEmail(second.userId)).toBeNull();
		
		// Saving the own address again is allowed
		expect((await syncApp.post("/api/user/saveSyncEmail", { ...first, email })).success).toBe(true);
	});
});

describe("UserController device sessions (e2e)", () => {
	const syncApp = createSyncApp();
	let db: Kysely<KyselyDatabase>;
	
	beforeEach(async () => {
		await syncApp.init();
		db = syncApp.db;
	});
	
	afterEach(async () => {
		await syncApp.close();
	});
	
	/** Creates a user with a second device that joined via a join code */
	async function createUserWithTwoDevices() {
		const first = await syncApp.createUser();
		const { joinSecret, joinCode } = await syncApp.requestJoin();
		await syncApp.post("/api/join/search", { ...first, joinCode });
		await syncApp.post("/api/join/approve", { ...first, joinCode });
		const second = (await syncApp.post("/api/join/accept", { joinSecret })).data as { userId: number; token: string };
		return { first, second };
	}
	
	it("stores device tokens only as hash and CalDAV tokens as is", async () => {
		const { userId, token } = await syncApp.createUser();
		const calDav = (await syncApp.post("/api/caldavSession/create", { userId, token, description: "calendar" })).data;
		
		const stored = await db.selectFrom("Session").select(["token", "isCalDav"]).where("userId", "=", userId).orderBy("sessionId").execute();
		expect(stored.map((session) => session.token)).toEqual([hashSecret(token), calDav.token]);
		expect((await syncApp.post("/api/session/list", { userId, token })).success).toBe(true);
		await syncApp.post("/api/session/list", { userId, token: hashSecret(token) }, 401);
		// CalDAV sessions can not be used for the sync
		expect((await syncApp.post("/api/session/list", { userId, token: calDav.token }, 401)).message).toBe("errorNoPermission");
	});
	
	it("lists device sessions and marks the current one", async () => {
		const { first, second } = await createUserWithTwoDevices();
		await syncApp.post("/api/caldavSession/create", { ...first, description: "calendar" });
		
		const res = await syncApp.post("/api/session/list", second);
		expect(res.success).toBe(true);
		expect(res.data.map((session: { description: string; isCurrent: boolean }) => [session.description, session.isCurrent]))
			.toEqual([["existing", 0], ["new device", 1]]);
		expect(res.data[0]).not.toHaveProperty("token");
	});
	
	it("deletes another device session", async () => {
		const { first, second } = await createUserWithTwoDevices();
		const sessions = (await syncApp.post("/api/session/list", first)).data as { sessionId: number; isCurrent: boolean }[];
		const otherSession = sessions.find((session) => !session.isCurrent)!;
		
		// Users can only delete their own sessions
		const stranger = await syncApp.createUser();
		await syncApp.post("/api/session/delete", { ...stranger, sessionId: otherSession.sessionId });
		expect(
			((await syncApp.post("/api/session/list", second)).data as { sessionId: number; isCurrent: boolean }[])
				.some(entry => entry.sessionId === otherSession.sessionId)
		).toBe(true);
		
		expect((await syncApp.post("/api/session/delete", { ...first, sessionId: otherSession.sessionId })).success).toBe(true);
		expect(
			((await syncApp.post("/api/session/list", first)).data as { sessionId: number; isCurrent: boolean }[])
				.some(entry => entry.sessionId === otherSession.sessionId)
		).toBe(false);
	});
	
	it("deletes the current session when a device disconnects", async () => {
		const { first, second } = await createUserWithTwoDevices();
		expect((await syncApp.post("/api/session/deleteCurrent", second)).success).toBe(true);
		await syncApp.post("/api/session/list", second, 401)
		expect((await syncApp.post("/api/session/list", first)).success).toBe(true);
	});
});
