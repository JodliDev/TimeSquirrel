import { Test, TestingModule } from "@nestjs/testing";
import { INestApplication } from "@nestjs/common";
import request from "supertest";
import { App } from "supertest/types";
import { AppModule } from "../src/app.module";

describe("SyncController (e2e)", () => {
	let app: INestApplication<App>;

	beforeEach(async () => {
		const moduleFixture: TestingModule = await Test.createTestingModule({
			imports: [AppModule],
		}).compile();

		app = moduleFixture.createNestApplication();
		await app.init();
	});

	afterEach(async () => {
		await app.close();
	});

	it("should deny sync without valid session", async () => {
		const res = await request(app.getHttpServer())
			.post("/api/sync")
			.send({
				userId: 999999,
				token: "invalid-token",
				lastSync: 0,
			})
			.expect(201);

		expect(res.body).toEqual({
			success: false,
			message: "errorNoPermission",
		});
	});

	it("should perform sync with a registered and logged-in user", async () => {
		const uniqueSuffix = Date.now().toString() + Math.random().toString(36).replace(/[^a-zA-Z0-9]/g, "");
		const username = `syncuser${uniqueSuffix}`;
		const syncId = `proj${uniqueSuffix}`;

		// Register a user
		const regRes = await request(app.getHttpServer())
			.post("/register")
			.send({ username, password: "password123" })
			.expect(201);

		expect(regRes.body.success).toBe(true);

		// Login
		const loginRes = await request(app.getHttpServer())
			.post("/login")
			.send({ username, password: "password123" })
			.expect(201);

		expect(loginRes.body.success).toBe(true);
		const { userId, token } = loginRes.body.data;

		// Initial sync with updates
		const payload1 = {
			syncId,
			name: "E2E Project",
			lastChange: 1000,
		};

		const syncRes1 = await request(app.getHttpServer())
			.post("/api/sync")
			.send({
				userId,
				token,
				lastSync: 0,
				updates: {
					project: [payload1],
				},
			})
			.expect(201);

		expect(syncRes1.body.success).toBe(true);
		expect(syncRes1.body.data).toEqual([JSON.stringify(payload1)]);

		// Update payload with newer lastChange
		const payload1Updated = {
			syncId,
			name: "E2E Project Renamed",
			lastChange: 2000,
		};

		const syncRes2 = await request(app.getHttpServer())
			.post("/api/sync")
			.send({
				userId,
				token,
				lastSync: 0,
				updates: {
					project: [payload1Updated],
				},
			})
			.expect(201);

		expect(syncRes2.body.success).toBe(true);
		expect(syncRes2.body.data).toEqual([JSON.stringify(payload1Updated)]);
	});
});
