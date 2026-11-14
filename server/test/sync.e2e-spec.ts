import { describe, it, expect, beforeEach, afterEach } from "vitest";
import { Test, TestingModule } from "@nestjs/testing";
import { INestApplication } from "@nestjs/common";
import request from "supertest";
import { App } from "supertest/types";
import { AppModule } from "../src/app.module";
import { createPayloadMap, PROJECT_TABLE } from "../src/sync.service";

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

	it("should perform sync with a registered and logged-in user and handle deletions", async () => {
		const uniqueSuffix = Date.now().toString() + Math.random().toString(36).replace(/[^a-zA-Z0-9]/g, "");
		const username = `syncuser${uniqueSuffix}`;
		const syncIdHash = `proj${uniqueSuffix}`;

		// Register a user
		const regRes = await request(app.getHttpServer())
			.post("/register")
			.send({ username, password: "password123" })
			.expect(201);

		expect(regRes.body.success).toBe(true);

		// Login session 1
		const loginRes1 = await request(app.getHttpServer())
			.post("/login")
			.send({ username, password: "password123", description: "device1" })
			.expect(201);

		expect(loginRes1.body.success).toBe(true);
		const { userId, token: token1 } = loginRes1.body.data;

		// Login session 2 (second device)
		const loginRes2 = await request(app.getHttpServer())
			.post("/login")
			.send({ username, password: "password123", description: "device2" })
			.expect(201);

		expect(loginRes2.body.success).toBe(true);
		const { token: token2 } = loginRes2.body.data;

		// Initial sync with updates on device 1
		const payload1 = {
			syncIdHash,
			name: "E2E Project",
			lastChange: 1000,
		};

		const syncRes1 = await request(app.getHttpServer())
			.post("/api/sync")
			.send({
				userId,
				token: token1,
				lastSync: 0,
				updates: {
					[PROJECT_TABLE]: [payload1],
				},
			})
			.expect(201);

		expect(syncRes1.body.success).toBe(true);
		expect(syncRes1.body.data).toEqual({
			updates: createPayloadMap(),
			deletions: [],
		});

		// Device 2 syncs and receives the updated project
		const syncResDevice2 = await request(app.getHttpServer())
			.post("/api/sync")
			.send({
				userId,
				token: token2,
				lastSync: 0,
			})
			.expect(201);

		expect(syncResDevice2.body.success).toBe(true);
		expect(syncResDevice2.body.data.updates[PROJECT_TABLE]).toEqual([JSON.stringify(payload1)]);

		// Device 1 deletes the project
		const syncResDelete = await request(app.getHttpServer())
			.post("/api/sync")
			.send({
				userId,
				token: token1,
				lastSync: Date.now() - 5000,
				deletions: [
					{
						syncIdHash,
						table: PROJECT_TABLE,
						deleteDate: 3000,
					},
				],
			})
			.expect(201);

		expect(syncResDelete.body.success).toBe(true);

		// Device 2 syncs and receives the deletion
		const syncResDevice2ReceiveDelete = await request(app.getHttpServer())
			.post("/api/sync")
			.send({
				userId,
				token: token2,
				lastSync: Date.now() - 5000,
			})
			.expect(201);

		expect(syncResDevice2ReceiveDelete.body.success).toBe(true);
		expect(syncResDevice2ReceiveDelete.body.data.deletions.length).toBe(1);
		expect(syncResDevice2ReceiveDelete.body.data.deletions[0].syncIdHash).toBe(syncIdHash);
		expect(syncResDevice2ReceiveDelete.body.data.deletions[0].tableName).toBe(PROJECT_TABLE);

		// Sync again now that both sessions have synced past the deletion
		const syncResAfterSync = await request(app.getHttpServer())
			.post("/api/sync")
			.send({
				userId,
				token: token1,
				lastSync: 0,
			})
			.expect(201);

		expect(syncResAfterSync.body.success).toBe(true);
		// Deletions are kept after all sessions have synced past them (they are only removed by the daily cleanup)
		expect(syncResAfterSync.body.data.deletions.length).toBe(1);
		expect(syncResAfterSync.body.data.deletions[0].syncIdHash).toBe(syncIdHash);
		// SyncEntry was deleted, so no project entries should be returned
		expect(syncResAfterSync.body.data.updates[PROJECT_TABLE]).toEqual([]);
	});
});
