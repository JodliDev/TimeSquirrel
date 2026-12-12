import { describe, it, expect, beforeEach, afterEach } from "vitest";
import { createSyncApp } from "./sync-app";
import { hashSecret } from "../src/hash";
import {
	JOIN_CODE_CHARACTERS,
	JOIN_CODE_LENGTH,
	MAX_EMAIL_REQUESTS_PER_WINDOW,
	MAX_FAILED_EMAIL_ATTEMPTS,
	MAX_SEARCHES_PER_WINDOW,
} from "../src/services/join.service";


describe("JoinController (e2e)", () => {
	const syncApp = createSyncApp();
	
	beforeEach(async () => {
		await syncApp.init();
	});
	
	afterEach(async () => {
		await syncApp.close();
	});
	
	async function post(path: string, body: object, expectedStatus: number = 201) {
		return syncApp.post(path, body, expectedStatus);
	}
	
	async function createUser(): Promise<{ userId: number; userToken: string; token: string }> {
		return syncApp.createUser();
	}
	
	async function requestJoin(): Promise<{ joinSecret: string; joinCode: string }> {
		return syncApp.requestJoin();
	}
	
	it("should create a user with a valid session", async () => {
		const { userId, userToken, token } = await createUser();
		expect(userToken).toMatch(/^[0-9a-f]{64}$/);
		const { userPassword } = await syncApp.db.selectFrom("User").select("userPassword").where("userId", "=", userId).executeTakeFirstOrThrow();
		expect(userToken).toBe(hashSecret(userPassword));
		expect(userToken).not.toBe(userPassword);
		expect((await post("/confirmSession", { userId, token })).success).toBe(true);
	});

	it("should create users with random ids of at least 5 digits", async () => {
		const first = await createUser();
		const second = await createUser();
		expect(first.userId).toBeGreaterThanOrEqual(10_000);
		expect(second.userId).toBeGreaterThanOrEqual(10_000);
		expect(second.userId).not.toBe(first.userId + 1);
	});

	it("should return an alphanumeric join code and a join secret", async () => {
		const { joinSecret, joinCode } = await requestJoin();
		expect(joinCode).toMatch(new RegExp(`^[${JOIN_CODE_CHARACTERS}]{${JOIN_CODE_LENGTH}}$`));
		expect(joinSecret).toMatch(/^[0-9a-f]{64}$/);
	});
	
	it("should add a device after search, approve and accept", async () => {
		const { userId, userToken, token } = await createUser();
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
		expect(acceptRes.data.userToken).toBe(userToken);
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
		expect(await post("/api/join/search", { userId, token, joinCode: "ZZZZZZ" })).toEqual({ success: false, message: "joinCodeInvalid" });
		expect(await post("/api/join/approve", { userId, token, joinCode: "ZZZZZZ" })).toEqual({ success: false, message: "joinCodeInvalid" });
		expect(await post("/api/join/status", { joinSecret: "unknown" })).toEqual({ success: false, message: "joinCodeExpired" });
		expect(await post("/api/join/accept", {})).toEqual({ success: false, message: "joinCodeExpired" });
	});
	
	it("should accept join codes in lower case and with spaces", async () => {
		const { userId, token } = await createUser();
		const { joinCode } = await requestJoin();
		const enteredCode = ` ${joinCode.slice(0, 3).toLowerCase()} ${joinCode.slice(3)} `;
		expect((await post("/api/join/search", { userId, token, joinCode: enteredCode })).success).toBe(true);
		expect((await post("/api/join/approve", { userId, token, joinCode: enteredCode })).success).toBe(true);
	});
	
	it("should deny searching without a valid session", async () => {
		const { joinCode } = await requestJoin();
		expect(await post("/api/join/search", { userId: 999999, token: "invalid-token", joinCode }, 401))
			.toEqual({ success: false, message: "errorNoPermission" });
	});
	
	it("should limit the number of searches per user", async () => {
		const user = await createUser();
		const otherUser = await createUser();
		// Requests without a valid session do not count towards the limit of the user
		for(let i = 0; i < MAX_SEARCHES_PER_WINDOW; ++i) {
			await post("/api/join/search", { userId: user.userId, token: "invalid-token", joinCode: "ZZZZZZ" }, 401);
		}
		for(let i = 0; i < MAX_SEARCHES_PER_WINDOW; ++i) {
			expect((await post("/api/join/search", { ...user, joinCode: "ZZZZZZ" })).message).toBe("joinCodeInvalid");
		}
		const { joinCode } = await requestJoin();
		expect(await post("/api/join/search", { ...user, joinCode })).toEqual({ success: false, message: "tooManyRequests" });
		expect((await post("/api/join/search", { ...otherUser, joinCode })).success).toBe(true);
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
		const joinCode = sentMails.at(-1)!.text.match(/is: (\w+)/)![1];
		return { joinSecret: body.data.joinSecret as string, joinCode };
	}
	
	it("should send the join code via email and create a session for the correct code", async () => {
		const { userId, userToken, email } = await createUserWithEmail();
		const { joinSecret, joinCode } = await requestEmail(email);
		expect(sentMails.at(-1)!.to).toBe(email);
		expect(joinSecret).toMatch(/^[0-9a-f]{64}$/);
		
		const res = await syncApp.post("/api/join/approveEmail", { joinSecret, joinCode: joinCode.toLowerCase() });
		expect(res.success).toBe(true);
		expect(res.data.userId).toBe(userId);
		expect(res.data.userToken).toBe(userToken);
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
		const wrongCode = joinCode === "ZZZZZZ" ? "YYYYYY" : "ZZZZZZ";
		
		for(let i = 1; i < MAX_FAILED_EMAIL_ATTEMPTS; ++i) {
			expect((await syncApp.post("/api/join/approveEmail", { joinSecret, joinCode: wrongCode })).message).toBe("joinCodeWrong");
		}
		expect((await syncApp.post("/api/join/approveEmail", { joinSecret, joinCode: wrongCode })).message).toBe("tooManyRequests");
		expect((await syncApp.post("/api/join/approveEmail", { joinSecret, joinCode })).message).toBe("joinCodeExpired");
	});
	
	it("should limit the number of emails per user", async () => {
		const { email } = await createUserWithEmail();
		for(let i = 0; i < MAX_EMAIL_REQUESTS_PER_WINDOW; ++i) {
			await requestEmail(email);
		}
		const res = await syncApp.post("/api/join/requestEmail", { email });
		expect(res).toEqual({ success: false, message: "tooManyRequests" });
		expect(sentMails).toHaveLength(MAX_EMAIL_REQUESTS_PER_WINDOW);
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
