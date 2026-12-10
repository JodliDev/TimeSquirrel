import { describe, it, expect, beforeEach, afterEach } from "vitest";
import { createPayloadMap, PROJECT_TABLE } from "../src/sync.service";
import { createSyncApp } from "./sync-app";

describe("SyncController (e2e)", () => {
	const syncApp = createSyncApp();

	beforeEach(async () => {
		await syncApp.init();
	});

	afterEach(async () => {
		await syncApp.close();
	});
	
	it("should deny sync without valid session", async () => {
		const res = await syncApp.post("/api/sync", {
			userId: 999999,
			token: "invalid-token",
			lastSync: 0,
		}, 401);

		expect(res).toEqual({
			success: false,
			message: "errorNoPermission",
		});
	});

	it("should perform sync with a registered and logged-in user and handle deletions", async () => {
		const uniqueSuffix = Date.now().toString() + Math.random().toString(36).replace(/[^a-zA-Z0-9]/g, "");
		const syncIdHash = `proj${uniqueSuffix}`;
		
		// Create both users and connect them
		const { userId, token: token1 } = await syncApp.createUser();
		const { joinSecret, joinCode } = await syncApp.requestJoin();
		
		expect((await syncApp.post("/api/join/search", { userId, token: token1, joinCode })).success).toBe(true);
		expect((await syncApp.post("/api/join/approve", { userId, token: token1, joinCode, existingDescription: "test" })).success).toBe(true);
		
		expect((await syncApp.post("/api/join/status", { joinSecret })).success).toBe(true);
		const acceptRes = await syncApp.post("/api/join/accept", { joinSecret });
		
		expect(acceptRes.success).toBe(true);
		const { token: token2 } = acceptRes.data;
		

		// Initial sync with updates on device 1
		const payload1 = {
			syncIdHash,
			name: "E2E Project",
			lastChange: 1000,
		};
		
		const syncRes1 = await syncApp.post("/api/sync", {
			userId,
			token: token1,
			lastSync: 0,
			updates: {
				[PROJECT_TABLE]: [payload1],
			},
		});

		expect(syncRes1.success).toBe(true);
		expect(syncRes1.data).toEqual({
			updates: createPayloadMap(),
			deletions: [],
			teamId: null,
			permissions: null,
		});

		// Device 2 syncs and receives the updated project
		const syncResDevice2 = await syncApp.post("/api/sync", {
			userId,
			token: token2,
			lastSync: 0,
		});

		expect(syncResDevice2.success).toBe(true);
		// The server adds the userId of the creator and isTeam (if missing)
		expect(syncResDevice2.data.updates[PROJECT_TABLE]).toEqual([JSON.stringify({ ...payload1, userId, isTeam: false })]);

		// Device 1 deletes the project
		const syncResDelete = await syncApp.post("/api/sync", {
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
		});

		expect(syncResDelete.success).toBe(true);

		// Device 2 syncs and receives the deletion
		const syncResDevice2ReceiveDelete = await syncApp.post("/api/sync", {
			userId,
			token: token2,
			lastSync: Date.now() - 5000,
		});

		expect(syncResDevice2ReceiveDelete.success).toBe(true);
		expect(syncResDevice2ReceiveDelete.data.deletions.length).toBe(1);
		expect(syncResDevice2ReceiveDelete.data.deletions[0].syncIdHash).toBe(syncIdHash);
		expect(syncResDevice2ReceiveDelete.data.deletions[0].tableName).toBe(PROJECT_TABLE);

		// Sync again now that both sessions have synced past the deletion
		const syncResAfterSync = await syncApp.post("/api/sync", {
			userId,
			token: token1,
			lastSync: 0,
		});

		expect(syncResAfterSync.success).toBe(true);
		// Deletions are kept after all sessions have synced past them (they are only removed by the daily cleanup)
		expect(syncResAfterSync.data.deletions.length).toBe(1);
		expect(syncResAfterSync.data.deletions[0].syncIdHash).toBe(syncIdHash);
		// SyncEntry was deleted, so no project entries should be returned
		expect(syncResAfterSync.data.updates[PROJECT_TABLE]).toEqual([]);
	});
});
