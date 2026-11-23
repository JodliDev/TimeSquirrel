import { describe, it, expect, beforeEach, afterEach } from "vitest";
import { Test, TestingModule } from "@nestjs/testing";
import { INestApplication } from "@nestjs/common";
import request from "supertest";
import { App } from "supertest/types";
import { AppModule } from "../src/app.module";
import { MailService } from "../src/mail.service";
import { MAX_FAILED_EMAIL_ATTEMPTS } from "../src/join.service";


/** @param mailService replaces the {@link MailService}, e.g. to read sent emails */
export function createSyncApp(mailService?: Pick<MailService, "send">) {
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
			const builder = Test.createTestingModule({
				imports: [AppModule],
			});
			if(mailService) {
				builder.overrideProvider(MailService).useValue(mailService);
			}
			const moduleFixture: TestingModule = await builder.compile();
			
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

describe("JoinController email join (e2e)", () => {
	const sentMails: { to: string; subject: string; text: string }[] = [];
	const syncApp = createSyncApp({
		send: async (to: string, subject: string, text: string) => {
			sentMails.push({ to, subject, text });
		},
	});
	
	beforeEach(async () => {
		sentMails.length = 0;
		await syncApp.init();
	});
	
	afterEach(async () => {
		await syncApp.close();
	});
	
	/** Creates a user with a unique email address */
	async function createUserWithEmail() {
		const user = await syncApp.createUser();
		const email = `join-${user.userId}-${Date.now()}@example.com`;
		expect((await syncApp.post("/api/saveSyncEmail", { ...user, email })).success).toBe(true);
		return { ...user, email };
	}
	
	async function requestEmail(email: string) {
		const body = await syncApp.post("/api/join/requestEmail", { email: email.toUpperCase(), newDescription: "new device" });
		expect(body.success).toBe(true);
		const joinCode = Number(sentMails.at(-1)!.text.match(/\d{5}/)![0]);
		return { joinSecret: body.data.joinSecret as string, joinCode };
	}
	
	it("should send the join code via email and create a session for the correct code", async () => {
		const { userId, email } = await createUserWithEmail();
		const { joinSecret, joinCode } = await requestEmail(email);
		expect(sentMails.at(-1)!.to).toBe(email);
		expect(joinSecret).toMatch(/^[0-9a-f]{64}$/);
		
		const res = await syncApp.post("/api/join/approveEmail", { joinSecret, joinCode });
		expect(res.success).toBe(true);
		expect(res.data.userId).toBe(userId);
		expect((await syncApp.post("/confirmSession", res.data)).success).toBe(true);
		
		// The request can only be used once
		expect((await syncApp.post("/api/join/approveEmail", { joinSecret, joinCode })).message).toBe("joinCodeExpired");
	});
	
	it("should reject unknown and invalid email addresses", async () => {
		const unknown = await syncApp.post("/api/join/requestEmail", { email: `unknown-${Date.now()}@example.com` });
		expect(unknown).toEqual({ success: false, message: "emailUnknown" });
		const invalid = await syncApp.post("/api/join/requestEmail", { email: "invalid" });
		expect(invalid).toEqual({ success: false, message: "emailInvalid" });
		expect(sentMails).toHaveLength(0);
	});
	
	it("should delete the request after too many wrong codes", async () => {
		const { email } = await createUserWithEmail();
		const { joinSecret, joinCode } = await requestEmail(email);
		const wrongCode = joinCode === 10000 ? 10001 : joinCode - 1;
		
		for(let i = 1; i < MAX_FAILED_EMAIL_ATTEMPTS; ++i) {
			expect((await syncApp.post("/api/join/approveEmail", { joinSecret, joinCode: wrongCode })).message).toBe("joinCodeWrong");
		}
		expect((await syncApp.post("/api/join/approveEmail", { joinSecret, joinCode: wrongCode })).message).toBe("tooManyRequests");
		expect((await syncApp.post("/api/join/approveEmail", { joinSecret, joinCode })).message).toBe("joinCodeExpired");
	});
	
	it("should not let email requests be used via the device join process", async () => {
		const { userId, token, email } = await createUserWithEmail();
		const { joinSecret, joinCode } = await requestEmail(email);
		
		expect((await syncApp.post("/api/join/search", { userId, token, joinCode })).message).toBe("joinCodeInvalid");
		expect((await syncApp.post("/api/join/approve", { userId, token, joinCode })).message).toBe("joinCodeInvalid");
		expect((await syncApp.post("/api/join/accept", { joinSecret })).message).toBe("joinRequestNotApproved");
	});
	
	it("should not let device requests be approved via email", async () => {
		const { userId, token } = await syncApp.createUser();
		const { joinSecret, joinCode } = await syncApp.requestJoin();
		// Claimed, but not approved yet by the existing device
		expect((await syncApp.post("/api/join/search", { userId, token, joinCode })).success).toBe(true);
		
		expect((await syncApp.post("/api/join/approveEmail", { joinSecret, joinCode })).message).toBe("joinCodeExpired");
	});
});
