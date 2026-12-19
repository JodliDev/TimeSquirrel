import { describe, it, expect, beforeEach, afterEach } from "vitest";
import { createPayloadMap, MAX_DOWNLOAD_ENTRIES, PROJECT_TABLE, RECORDINGS_TABLE, SyncService } from "../src/services/sync.service";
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
			cursor: 0,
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
			updates: {
				[PROJECT_TABLE]: [payload1],
			},
		});

		expect(syncRes1.success).toBe(true);
		expect(syncRes1.data).toEqual({
			updates: createPayloadMap(),
			deletions: [],
			cursor: expect.any(Number),
			hasMore: false,
			teamId: null,
			permissions: null,
			purchaseIdVersion: 0,
		});

		// Device 2 syncs and receives the updated project
		const syncResDevice2 = await syncApp.post("/api/sync", {
			userId,
			token: token2,
		});

		expect(syncResDevice2.success).toBe(true);
		// The server adds the userId of the creator and isTeam (if missing)
		expect(syncResDevice2.data.updates[PROJECT_TABLE]).toEqual([JSON.stringify({ ...payload1, userId, isTeam: false })]);

		// Device 1 deletes the project
		const syncResDelete = await syncApp.post("/api/sync", {
			userId,
			token: token1,
			cursor: syncRes1.data.cursor,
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
			cursor: syncResDevice2.data.cursor,
		});

		expect(syncResDevice2ReceiveDelete.success).toBe(true);
		expect(syncResDevice2ReceiveDelete.data.deletions.length).toBe(1);
		expect(syncResDevice2ReceiveDelete.data.deletions[0].syncIdHash).toBe(syncIdHash);
		expect(syncResDevice2ReceiveDelete.data.deletions[0].tableName).toBe(PROJECT_TABLE);
		// Only changes after the cursor are sent
		expect(syncResDevice2ReceiveDelete.data.updates[PROJECT_TABLE]).toEqual([]);

		// Sync again now that both sessions have synced past the deletion
		const syncResAfterSync = await syncApp.post("/api/sync", {
			userId,
			token: token1,
			cursor: 0,
		});

		expect(syncResAfterSync.success).toBe(true);
		// Deletions are kept after all sessions have synced past them (they are only removed by the daily cleanup)
		expect(syncResAfterSync.data.deletions.length).toBe(1);
		expect(syncResAfterSync.data.deletions[0].syncIdHash).toBe(syncIdHash);
		// SyncEntry was deleted, so no project entries should be returned
		expect(syncResAfterSync.data.updates[PROJECT_TABLE]).toEqual([]);
	});

	describe("cursor", () => {
		let userId: number;
		let token: string;
		
		beforeEach(async () => {
			({ userId, token } = await syncApp.createUser());
		});
		
		const recording = (syncIdHash: string, lastChange = 1000) => ({ syncIdHash, lastChange });
		
		async function upload(updates: unknown[], deletions: unknown[] = []) {
			const res = await syncApp.post("/api/sync", { userId, token, updates: { [RECORDINGS_TABLE]: updates }, deletions });
			expect(res.success).toBe(true);
			return res.data;
		}
		
		/** Syncs from [cursor] until the server has no more changes */
		async function pullAll(cursor = 0) {
			const pages: { updates: Record<string, string[]>; deletions: { syncIdHash: string }[]; cursor: number; hasMore: boolean }[] = [];
			do {
				const res = await syncApp.post("/api/sync", { userId, token, cursor });
				expect(res.success).toBe(true);
				pages.push(res.data);
				cursor = res.data.cursor;
			} while(pages[pages.length - 1].hasMore);
			const received = pages.flatMap((page) => page.updates[RECORDINGS_TABLE].map((payload) => JSON.parse(payload).syncIdHash));
			const deleted = pages.flatMap((page) => page.deletions.map((deletion) => deletion.syncIdHash));
			return { pages, received, deleted, cursor };
		}
		
		it("sends changes in pages of MAX_DOWNLOAD_ENTRIES", async () => {
			const ids = Array.from({ length: MAX_DOWNLOAD_ENTRIES * 2 + 50 }, (_, i) => `rec${i}`);
			await upload(ids.map((id) => recording(id)));
			
			const { pages, received } = await pullAll();
			
			expect(pages.map((page) => page.updates[RECORDINGS_TABLE].length)).toEqual([MAX_DOWNLOAD_ENTRIES, MAX_DOWNLOAD_ENTRIES, 50]);
			expect(pages.map((page) => page.hasMore)).toEqual([true, true, false]);
			expect(received).toEqual(ids);
		});
		
		it("does not send deletions before the entries that were changed before them", async () => {
			const ids = Array.from({ length: 150 }, (_, i) => `rec${i}`);
			await upload(ids.map((id) => recording(id)));
			const deletedIds = ids.slice(0, 10);
			await upload([], deletedIds.map((syncIdHash) => ({ syncIdHash, table: RECORDINGS_TABLE, deleteDate: 2000 })));
			
			const { pages, received, deleted } = await pullAll();
			
			// The deletions were made after all remaining 140 entries, so they come with the last page
			expect(pages.map((page) => [page.updates[RECORDINGS_TABLE].length, page.deletions.length])).toEqual([[100, 0], [40, 10]]);
			expect(received).toEqual(ids.slice(10));
			expect(deleted).toEqual(deletedIds);
		});
		
		it("only sends changes after the cursor", async () => {
			await upload([recording("a"), recording("b")]);
			const { cursor } = await pullAll();
			await upload([recording("a", 2000)]);
			
			expect((await pullAll(cursor)).received).toEqual(["a"]);
		});
		
		it("does not send the changes of a sync back to the device that sent them", async () => {
			const { cursor } = await pullAll();
			const response = await upload([recording("a")]);
			
			expect(response.updates[RECORDINGS_TABLE]).toEqual([]);
			expect((await pullAll(response.cursor)).received).toEqual([]);
			// Other devices receive it
			expect((await pullAll(cursor)).received).toEqual(["a"]);
		});
		
		it("continues the syncOrderIds of the database after a restart", async () => {
			await upload([recording("before")]);
			const syncOrderId = 1000;
			await syncApp.db.updateTable("SyncEntry").set({ syncOrderId }).where("syncIdHash", "=", "before").execute();
			await syncApp.module.get(SyncService).onModuleInit();
			
			await upload([recording("after")]);
			
			expect((await pullAll(syncOrderId)).received).toEqual(["after"]);
		});
		
		it("does not skip changes of syncs that run at the same time", async () => {
			// Called directly, since too many parallel requests are refused by the test server
			const syncService = syncApp.module.get(SyncService);
			const scope = { userId, teamId: null, permissions: null };
			const ids = Array.from({ length: 20 }, (_, i) => `rec${i}`);
			const received: string[] = [];
			let cursor = 0;
			await Promise.all([
				...ids.map((id) => syncService.sync(scope, token, undefined, { [RECORDINGS_TABLE]: [recording(id)] })),
				...ids.map(async () => {
					const res = await syncService.sync(scope, token, cursor);
					// Responses can arrive in a different order than they were sent
					if(res.data.cursor! > cursor) {
						cursor = res.data.cursor!;
						received.push(...res.data.updates[RECORDINGS_TABLE].map((payload) => JSON.parse(payload).syncIdHash));
					}
				}),
			]);
			received.push(...(await pullAll(cursor)).received);
			
			expect(new Set(received)).toEqual(new Set(ids));
		});
	});

	describe("faulty clients", () => {
		/** Syncs [updates] as a new user and returns the stored payloads by syncIdHash */
		async function syncAndRead(updates: Record<string, unknown[]>[]): Promise<Record<string, Record<string, unknown>>> {
			const user = await syncApp.createUser();
			for(const update of updates) {
				expect((await syncApp.post("/api/sync", { ...user, updates: update })).success).toBe(true);
			}
			const rows = await syncApp.db.selectFrom("SyncEntry").select("payload").where("userId", "=", user.userId).execute();
			return Object.fromEntries(rows.map(({ payload }) => JSON.parse(payload)).map((payload) => [payload.syncIdHash, payload]));
		}

		it("should limit lastChange values to the current time", async () => {
			const before = Date.now();
			const stored = await syncAndRead([{ [PROJECT_TABLE]: [{ syncIdHash: "far", name: "Far", lastChange: 9_000_000_000_000_000 }] }]);
			expect(stored.far.lastChange).toBeGreaterThanOrEqual(before);
			expect(stored.far.lastChange).toBeLessThanOrEqual(Date.now());
		});
	});
});
