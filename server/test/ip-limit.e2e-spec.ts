import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { NestExpressApplication } from "@nestjs/platform-express";
import request from "supertest";
import { Kysely } from "kysely";
import { createTestingModule, startApp } from "./test-module";
import { KyselyDatabase } from "../src/database/definitions";
import { MAX_FAILED_LOGINS_PER_WINDOW } from "../src/services/caldav.service";

describe("Limits per IP (e2e)", () => {
	let app: NestExpressApplication;
	let db: Kysely<KyselyDatabase>;
	
	beforeEach(async () => {
		const moduleFixture = await createTestingModule({ ipLimits: true }).compile();
		app = moduleFixture.createNestApplication<NestExpressApplication>();
		// Like TRUST_PROXY=true (see main.ts), so the tests can send requests from different IPs via X-Forwarded-For
		app.set("trust proxy", true);
		await startApp(app);
		db = moduleFixture.get("DATABASE_CONNECTION");
	});
	
	afterEach(async () => {
		await app.close();
		await db.destroy();
	});
	
	function post(path: string, ip: string, body: object = {}) {
		return request(app.getHttpServer()).post(path).set("X-Forwarded-For", ip).send(body);
	}
	
	it("limits the creation of users per IP", async () => {
		for(let i = 0; i < 5; ++i) {
			const res = await post("/api/user/createUser", "203.0.113.1").expect(201);
			expect(res.body.success).toBe(true);
		}
		const blocked = await post("/api/user/createUser", "203.0.113.1").expect(429);
		expect(blocked.body).toEqual({ success: false, message: "tooManyRequests" });
		expect(Number(blocked.headers["retry-after-ip"])).toBeGreaterThan(0);
		
		// Other IPs are not affected
		expect((await post("/api/user/createUser", "203.0.113.2").expect(201)).body.success).toBe(true);
		expect(await db.selectFrom("User").select("userId").execute()).toHaveLength(6);
	});
	
	it("counts every route on its own", async () => {
		for(let i = 0; i < 10; ++i) {
			await post("/api/join/requestEmail", "203.0.113.1", { email: "unknown@example.com" }).expect(201);
		}
		await post("/api/join/requestEmail", "203.0.113.1", { email: "unknown@example.com" }).expect(429);
		await post("/api/user/createUser", "203.0.113.1").expect(201);
	});
	
	it("allows a new device to poll the status of its join request", async () => {
		const { joinSecret } = (await post("/api/join/request", "203.0.113.1").expect(201)).body.data;
		for(let i = 0; i < 60; ++i) {
			await post("/api/join/status", "203.0.113.1", { joinSecret }).expect(201);
		}
	});
	
	it("counts share link requests with unknown tokens", async () => {
		for(let i = 0; i < 60; ++i) {
			await post("/api/share/load", "203.0.113.1", { token: "unknown" }).expect(404);
		}
		await post("/api/share/load", "203.0.113.1", { token: "unknown" }).expect(429);
	});

	it("does not limit routes that need a session", async () => {
		const { userId, token } = (await post("/api/user/createUser", "203.0.113.1").expect(201)).body.data;
		for(let i = 0; i < 30; ++i) {
			await post("/api/user/setUserLabel", "203.0.113.1", { userId, token, userLabel: `label ${i}` }).expect(201);
		}
	});
	
	describe("CalDav", () => {
		let userId: number;
		let auth: string;
		
		beforeEach(async () => {
			userId = (await post("/api/user/createUser", "203.0.113.9").expect(201)).body.data.userId;
			const calDavToken = `caldav${Date.now()}`;
			await db.insertInto("Session").values({
				userId,
				token: calDavToken,
				expires: Date.now() + 1000 * 60 * 60,
				description: "caldav",
				isCalDav: true,
			}).execute();
			auth = `Basic ${Buffer.from(`${userId}:${calDavToken}`).toString("base64")}`;
		});
		
		function propfind(ip: string, authorization: string) {
			return request(app.getHttpServer())
				.propfind(`/caldav/cal/${userId}/`)
				.set("X-Forwarded-For", ip)
				.set("Authorization", authorization);
		}
		
		it("blocks an IP after too many failed logins", async () => {
			const wrong = `Basic ${Buffer.from(`${userId}:wrong`).toString("base64")}`;
			// Successful logins are not counted
			for(let i = 0; i < MAX_FAILED_LOGINS_PER_WINDOW + 5; ++i) {
				await propfind("203.0.113.1", auth).expect(207);
			}
			for(let i = 0; i < MAX_FAILED_LOGINS_PER_WINDOW; ++i) {
				await propfind("203.0.113.1", wrong).expect(401);
			}
			await propfind("203.0.113.1", auth).expect(207);
			
			// One more failed login blocks the IP, also for correct credentials
			await propfind("203.0.113.1", wrong).expect(401);
			await propfind("203.0.113.1", auth).expect(401);
			
			await propfind("203.0.113.2", auth).expect(207);
		});
	});
});
