import { describe, it, expect, beforeEach, afterEach } from "vitest";
import { createSyncApp } from "./sync-app";
import { DatabaseProvider } from "../src/database/database.provider";
import { Kysely } from "kysely";
import { KyselyDatabase } from "../src/database/definitions";
import { hashSecret } from "../src/hash";

describe("UserController saveSyncEmail (e2e)", () => {
	const syncApp = createSyncApp();
	let db: Kysely<KyselyDatabase>;
	
	beforeEach(async () => {
		await syncApp.init();
		db = await (DatabaseProvider as { useFactory: () => Promise<Kysely<KyselyDatabase>> }).useFactory();
	});
	
	afterEach(async () => {
		await db.destroy();
		await syncApp.close();
	});
	
	async function getEmail(userId: number) {
		const user = await db.selectFrom("User").select("email").where("userId", "=", userId).executeTakeFirst();
		return user?.email;
	}
	
	it("stores and removes the email of the user", async () => {
		const { userId, token } = await syncApp.createUser();
		
		const saved = await syncApp.post("/api/saveSyncEmail", { userId, token, email: ` test-${Date.now()}@example.com ` });
		expect(saved.success).toBe(true);
		expect(await getEmail(userId)).toMatch(/^test-\d+@example\.com$/);
		
		const removed = await syncApp.post("/api/saveSyncEmail", { userId, token, email: "" });
		expect(removed.success).toBe(true);
		expect(await getEmail(userId)).toBeNull();
	});
	
	it("rejects invalid credentials", async () => {
		const { userId } = await syncApp.createUser();
		const res = await syncApp.post("/api/saveSyncEmail", { userId, token: "wrong", email: "test@example.com" });
		expect(res.success).toBe(false);
		expect(res.message).toBe("errorNoPermission");
		expect(await getEmail(userId)).toBeNull();
	});
	
	it("rejects invalid email addresses", async () => {
		const { userId, token } = await syncApp.createUser();
		const res = await syncApp.post("/api/saveSyncEmail", { userId, token, email: "not an email" });
		expect(res.success).toBe(false);
		expect(res.message).toBe("emailInvalid");
	});
	
	it("rejects email addresses of other users", async () => {
		const first = await syncApp.createUser();
		const second = await syncApp.createUser();
		const email = `taken-${Date.now()}@example.com`;
		expect((await syncApp.post("/api/saveSyncEmail", { ...first, email })).success).toBe(true);
		
		const res = await syncApp.post("/api/saveSyncEmail", { ...second, email: email.toUpperCase() });
		expect(res.success).toBe(false);
		expect(res.message).toBe("emailAlreadyExists");
		expect(await getEmail(second.userId)).toBeNull();
		
		// Saving the own address again is allowed
		expect((await syncApp.post("/api/saveSyncEmail", { ...first, email })).success).toBe(true);
	});
});

describe("UserController device sessions (e2e)", () => {
	const syncApp = createSyncApp();
	let db: Kysely<KyselyDatabase>;
	
	beforeEach(async () => {
		await syncApp.init();
		db = await (DatabaseProvider as { useFactory: () => Promise<Kysely<KyselyDatabase>> }).useFactory();
	});
	
	afterEach(async () => {
		await db.destroy();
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
		const calDav = (await syncApp.post("/api/caldavSessions/create", { userId, token, description: "calendar" })).data;
		
		const stored = await db.selectFrom("Session").select(["token", "isCalDav"]).where("userId", "=", userId).orderBy("sessionId").execute();
		expect(stored.map((session) => session.token)).toEqual([hashSecret(token), calDav.token]);
		expect((await syncApp.post("/confirmSession", { userId, token })).success).toBe(true);
		expect((await syncApp.post("/confirmSession", { userId, token: hashSecret(token) })).success).toBe(false);
		// CalDAV sessions can not be used for the sync
		expect((await syncApp.post("/api/sessions/list", { userId, token: calDav.token })).message).toBe("errorNoPermission");
	});
	
	it("lists device sessions and marks the current one", async () => {
		const { first, second } = await createUserWithTwoDevices();
		await syncApp.post("/api/caldavSessions/create", { ...first, description: "calendar" });
		
		const res = await syncApp.post("/api/sessions/list", second);
		expect(res.success).toBe(true);
		expect(res.data.map((session: { description: string; isCurrent: boolean }) => [session.description, session.isCurrent]))
			.toEqual([["existing", 0], ["new device", 1]]);
		expect(res.data[0]).not.toHaveProperty("token");
	});
	
	it("deletes another device session", async () => {
		const { first, second } = await createUserWithTwoDevices();
		const sessions = (await syncApp.post("/api/sessions/list", first)).data as { sessionId: number; isCurrent: boolean }[];
		const otherSession = sessions.find((session) => !session.isCurrent)!;
		
		// Users can only delete their own sessions
		const stranger = await syncApp.createUser();
		await syncApp.post("/api/sessions/delete", { ...stranger, sessionId: otherSession.sessionId });
		expect((await syncApp.post("/confirmSession", second)).success).toBe(true);
		
		expect((await syncApp.post("/api/sessions/delete", { ...first, sessionId: otherSession.sessionId })).success).toBe(true);
		expect((await syncApp.post("/confirmSession", second)).success).toBe(false);
		expect((await syncApp.post("/confirmSession", first)).success).toBe(true);
	});
	
	it("deletes the current session when a device disconnects", async () => {
		const { first, second } = await createUserWithTwoDevices();
		expect((await syncApp.post("/api/sessions/deleteCurrent", second)).success).toBe(true);
		expect((await syncApp.post("/confirmSession", second)).success).toBe(false);
		expect((await syncApp.post("/confirmSession", first)).success).toBe(true);
	});
});
