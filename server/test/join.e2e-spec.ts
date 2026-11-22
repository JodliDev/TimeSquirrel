import { describe, it, expect, beforeEach, afterEach } from "vitest";
import { Test, TestingModule } from "@nestjs/testing";
import { INestApplication } from "@nestjs/common";
import request from "supertest";
import { App } from "supertest/types";
import { AppModule } from "../src/app.module";


export function createSyncApp() {
	let app: INestApplication<App>;
	
	async function post(path: string, body: object) {
		const res = await request(app.getHttpServer()).post(path).send(body).expect(201);
		return res.body;
	}
	async function createUser(): Promise<{ userId: number; token: string }> {
		const body = await post("/api/createUser", { description: "existing" });
		expect(body.success).toBe(true);
		return body.data;
	}
	
	async function requestJoin(): Promise<{ joinSecret: string; joinCode: number }> {
		const body = await post("/api/join/request", { newDescription: "new device" });
		expect(body.success).toBe(true);
		return body.data;
	}
	
	return {
		init: async() => {
			const moduleFixture: TestingModule = await Test.createTestingModule({
				imports: [AppModule],
			}).compile();
			
			app = moduleFixture.createNestApplication();
			await app.init();
		},
		close: async() => {
			await app.close();
		},
		post, createUser, requestJoin };
}
describe("JoinController (e2e)", () => {
	const syncApp = createSyncApp();
	
	beforeEach(async () => {
		await syncApp.init();
	});
	
	afterEach(async () => {
		await syncApp.close();
	});
	
	async function post(path: string, body: object) {
		return syncApp.post(path, body);
	}
	
	async function createUser(): Promise<{ userId: number; token: string }> {
		return syncApp.createUser();
	}
	
	async function requestJoin(): Promise<{ joinSecret: string; joinCode: number }> {
		return syncApp.requestJoin();
	}
	
	it("should create a user with a valid session", async () => {
		const { userId, token } = await createUser();
		expect((await post("/confirmSession", { userId, token })).success).toBe(true);
	});
	
	it("should return a 5 digit join code and a join secret", async () => {
		const { joinSecret, joinCode } = await requestJoin();
		expect(joinCode).toBeGreaterThanOrEqual(10000);
		expect(joinCode).toBeLessThanOrEqual(99999);
		expect(joinSecret).toMatch(/^[0-9a-f]{64}$/);
	});
	
	it("should add a device after search, approve and accept", async () => {
		const { userId, token } = await createUser();
		const { joinSecret, joinCode } = await requestJoin();
		
		expect(await post("/api/join/status", { joinSecret })).toEqual({ success: true, data: { approved: false } });
		expect(await post("/api/join/search", { userId, token, joinCode })).toEqual({ success: true, data: { newDescription: "new device" } });
		
		// Accepting is only possible after approval
		expect(await post("/api/join/accept", { joinSecret })).toEqual({ success: false, message: "joinRequestNotApproved" });
		
		expect(await post("/api/join/approve", { userId, token, joinCode, existingDescription: "laptop" })).toEqual({ success: true });
		expect(await post("/api/join/status", { joinSecret })).toEqual({
			success: true,
			data: { approved: true, existingDescription: "laptop" },
		});
		
		const acceptRes = await post("/api/join/accept", { joinSecret });
		expect(acceptRes.success).toBe(true);
		expect(acceptRes.data.userId).toBe(userId);
		expect(acceptRes.data.token).not.toBe(token);
		expect((await post("/confirmSession", { userId, token: acceptRes.data.token })).success).toBe(true);
		
		// The request is consumed
		expect(await post("/api/join/accept", { joinSecret })).toEqual({ success: false, message: "joinCodeExpired" });
		expect(await post("/api/join/status", { joinSecret })).toEqual({ success: false, message: "joinCodeExpired" });
	});
	
	it("should only let the first user claim a join code", async () => {
		const owner = await createUser();
		const attacker = await createUser();
		const { joinCode } = await requestJoin();
		
		expect((await post("/api/join/search", { ...attacker, joinCode })).success).toBe(true);
		expect(await post("/api/join/search", { ...owner, joinCode })).toEqual({ success: false, message: "joinCodeInvalid" });
		// Only the claiming user can approve
		expect(await post("/api/join/approve", { ...owner, joinCode })).toEqual({ success: false, message: "joinCodeInvalid" });
	});
	
	it("should remove rejected requests", async () => {
		const { userId, token } = await createUser();
		const { joinSecret, joinCode } = await requestJoin();
		await post("/api/join/search", { userId, token, joinCode });
		await post("/api/join/approve", { userId, token, joinCode });
		
		expect(await post("/api/join/reject", { joinSecret })).toEqual({ success: true });
		expect(await post("/api/join/accept", { joinSecret })).toEqual({ success: false, message: "joinCodeExpired" });
	});
	
	it("should reject unknown join codes and secrets", async () => {
		const { userId, token } = await createUser();
		expect(await post("/api/join/search", { userId, token, joinCode: 5 })).toEqual({ success: false, message: "joinCodeInvalid" });
		expect(await post("/api/join/approve", { userId, token, joinCode: 5 })).toEqual({ success: false, message: "joinCodeInvalid" });
		expect(await post("/api/join/status", { joinSecret: "unknown" })).toEqual({ success: false, message: "joinCodeExpired" });
		expect(await post("/api/join/accept", {})).toEqual({ success: false, message: "joinCodeExpired" });
	});
	
	it("should deny searching without a valid session", async () => {
		const { joinCode } = await requestJoin();
		expect(await post("/api/join/search", { userId: 999999, token: "invalid-token", joinCode }))
			.toEqual({ success: false, message: "errorNoPermission" });
	});
});
