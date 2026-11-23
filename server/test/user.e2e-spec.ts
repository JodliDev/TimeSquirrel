import { describe, it, expect, beforeEach, afterEach } from "vitest";
import { createSyncApp } from "./join.e2e-spec";
import { DatabaseProvider } from "../src/database/database.provider";
import { Kysely } from "kysely";
import { KyselyDatabase } from "../src/database/definitions";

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
