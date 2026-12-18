import { describe, it, expect, beforeEach, vi } from "vitest";
import { Test, TestingModule } from "@nestjs/testing";
import { SyncController } from "../../src/controller/sync.controller";
import { createPayloadMap, DELETION_RETENTION_MONTHS, PROJECT_TABLE, SyncService, TIMEBLOCK_TABLE } from "../../src/services/sync.service";
import { SessionService } from "../../src/services/session.service";
import { PaymentService } from "../../src/services/payment.service";
import { RevenueCatService } from "../../src/services/revenue-cat.service";
import { SyncNotifier } from "../../src/services/sync-notifier.service";

const personalScope = { userId: 1, teamId: null, permissions: null };

describe("SyncController", () => {
	let syncController: SyncController;
	let syncService: SyncService;
	let mockDb: any;

	beforeEach(async () => {
		mockDb = {
			selectFrom: vi.fn().mockReturnThis(),
			selectAll: vi.fn().mockReturnThis(),
			select: vi.fn().mockReturnThis(),
			where: vi.fn().mockReturnThis(),
			executeTakeFirst: vi.fn(),
			execute: vi.fn(),
			insertInto: vi.fn().mockReturnThis(),
			values: vi.fn().mockReturnThis(),
			updateTable: vi.fn().mockReturnThis(),
			set: vi.fn().mockReturnThis(),
			orderBy: vi.fn().mockReturnThis(),
			limit: vi.fn().mockReturnThis(),
			deleteFrom: vi.fn().mockReturnThis(),
			transaction: vi.fn(() => ({ execute: (callback: (trx: any) => any) => callback(mockDb) })),
		};

		const module: TestingModule = await Test.createTestingModule({
			controllers: [SyncController],
			providers: [
				SyncService,
				SyncNotifier,
				SessionService,
				PaymentService,
				RevenueCatService,
				{
					provide: "DATABASE_CONNECTION",
					useValue: mockDb,
				},
			],
		}).compile();

		syncController = module.get<SyncController>(SyncController);
		syncService = module.get<SyncService>(SyncService);
	});

	describe("Sync Operations", () => {
		beforeEach(() => {
			mockDb.executeTakeFirst.mockImplementation(async () => {
				return { expires: Date.now() + 1000 * 60 * 60 };
			});
			mockDb.execute.mockResolvedValue([]);
		});

		it("should insert new SyncPayload entry when syncIdHash does not exist", async () => {
			mockDb.executeTakeFirst
				.mockResolvedValueOnce(null); // existing SyncEntry check

			const payload = {
				syncIdHash: "proj-1",
				name: "Project 1",
				lastChange: 1000,
			};
			// Taken before the sync, since the server adds userId and isTeam to the sent payload
			const payloadJson = JSON.stringify(payload);

			mockDb.execute
				.mockResolvedValueOnce([
					{
						payload: payloadJson,
						tableName: PROJECT_TABLE,
						syncOrderId: 1,
					},
				]) // updatedEntries
				.mockResolvedValueOnce([]) // loadedDeletions
				.mockResolvedValueOnce(undefined) // insert SyncEntry
				.mockResolvedValueOnce(undefined); // update Session lastSync

			const res = await syncController.sync(personalScope, "valid-token", 0, {
				[PROJECT_TABLE]: [payload],
			});

			expect(res.success).toBe(true);
			expect(mockDb.insertInto).toHaveBeenCalledWith("SyncEntry");
			expect(mockDb.values).toHaveBeenCalledWith(
				expect.objectContaining({
					syncIdHash: "proj-1",
					userId: 1,
					tableName: PROJECT_TABLE,
					teamId: null,
					lastChange: 1000,
					// The server adds the userId of the creator and isTeam (if missing)
					payload: JSON.stringify({ syncIdHash: "proj-1", name: "Project 1", lastChange: 1000, userId: 1, isTeam: false }),
				})
			);
			const expectedUpdates = createPayloadMap();
			expectedUpdates[PROJECT_TABLE].push(payloadJson);
			expect(res.data).toEqual({
				updates: expectedUpdates,
				deletions: [],
				cursor: expect.any(Number),
				hasMore: false,
				teamId: null,
				permissions: null,
			});
		});

		it("should update existing SyncEntry when new lastChange is newer", async () => {
			mockDb.executeTakeFirst
				.mockResolvedValueOnce({
					syncId: 5,
					userId: 1,
					teamId: null,
					lastChange: 1000,
					overrideFor: null,
					projectIdHash: null,
				}); // existing SyncEntry check

			const payload = {
				syncIdHash: "proj-1",
				name: "Updated Project",
				lastChange: 2000,
			};

			mockDb.execute
				.mockResolvedValueOnce([
					{ payload: JSON.stringify(payload), tableName: PROJECT_TABLE, syncOrderId: 1 },
				]) // updatedEntries
				.mockResolvedValueOnce([]) // loadedDeletions
				.mockResolvedValueOnce(undefined) // update SyncEntry
				.mockResolvedValueOnce(undefined); // update Session lastSync

			const res = await syncController.sync(personalScope, "valid-token", 0,{
				[PROJECT_TABLE]: [payload],
			});

			expect(res.success).toBe(true);
			expect(mockDb.updateTable).toHaveBeenCalledWith("SyncEntry");
			expect(mockDb.set).toHaveBeenCalledWith(
				expect.objectContaining({
					tableName: PROJECT_TABLE,
					lastChange: 2000,
					payload: JSON.stringify({ syncIdHash: "proj-1", name: "Updated Project", lastChange: 2000, userId: 1, isTeam: false }),
				})
			);
			expect(mockDb.where).toHaveBeenCalledWith("syncId", "=", 5);
		});

		it("should NOT update existing SyncEntry when incoming lastChange is older or equal", async () => {
			mockDb.executeTakeFirst
				.mockResolvedValueOnce({
					syncId: 5,
					userId: 1,
					teamId: null,
					lastChange: 3000,
					overrideFor: null,
					projectIdHash: null,
				}); // existing SyncEntry has lastChange 3000

			const payload = {
				syncIdHash: "proj-1",
				name: "Older Project",
				lastChange: 2000,
			};

			mockDb.execute
				.mockResolvedValueOnce([]) // updatedEntries
				.mockResolvedValueOnce([]) // loadedDeletions
				.mockResolvedValueOnce(undefined); // update Session lastSync

			const res = await syncController.sync(personalScope, "valid-token", 0, {
				[PROJECT_TABLE]: [payload],
			});

			expect(res.success).toBe(true);
			expect(mockDb.updateTable).toHaveBeenCalledWith("Session");
			expect(mockDb.updateTable).not.toHaveBeenCalledWith("SyncEntry");
			expect(mockDb.insertInto).not.toHaveBeenCalledWith("SyncEntry");
		});

		it("should query and return payload of entries and deletions where syncOrderId is newer than cursor", async () => {
			mockDb.executeTakeFirst.mockResolvedValueOnce({
				expires: Date.now() + 1000 * 60 * 60,
			}); // session

			const sampleDeletions = [
				{
					deletionId: 1,
					userId: 1,
					syncIdHash: "del-hash-1",
					tableName: PROJECT_TABLE,
					deleteDate: 1600,
					syncDate: 1700,
					syncOrderId: 1600,
				},
			];

			const sampleEntries = [
				{
					payload: JSON.stringify({ syncIdHash: "proj-1", lastChange: 2000 }),
					tableName: PROJECT_TABLE,
					syncOrderId: 1601,
				},
				{
					payload: JSON.stringify({ syncIdHash: "tb-1", lastChange: 3000 }),
					tableName: TIMEBLOCK_TABLE,
					syncOrderId: 1602,
				},
			];

			mockDb.execute
				.mockResolvedValueOnce(sampleEntries) // updatedEntries
				.mockResolvedValueOnce(sampleDeletions) // loadedDeletions
				.mockResolvedValueOnce(undefined); // update Session lastSync

			const res = await syncController.sync(personalScope, "valid-token", 1500);

			expect(res.success).toBe(true);
			expect(mockDb.selectFrom).toHaveBeenCalledWith("Deletion");
			expect(mockDb.selectFrom).toHaveBeenCalledWith("SyncEntry");
			// Filtered by visibleTo()
			expect(mockDb.where).toHaveBeenCalledWith(expect.any(Function));
			expect(mockDb.where).toHaveBeenCalledWith("syncOrderId", ">", 1500);

			const expectedUpdates = createPayloadMap();
			expectedUpdates[PROJECT_TABLE].push(sampleEntries[0].payload);
			expectedUpdates[TIMEBLOCK_TABLE].push(sampleEntries[1].payload);

			expect(res.data).toEqual({
				updates: expectedUpdates,
				deletions: sampleDeletions,
				cursor: expect.any(Number),
				hasMore: false,
				teamId: null,
				permissions: null,
			});
		});

		it("should process deletions from SyncRequest: delete from SyncEntry and insert into Deletion", async () => {
			mockDb.executeTakeFirst
				.mockResolvedValueOnce({ syncId: 3, userId: 1, teamId: null, projectIdHash: "parent-project", overrideFor: null }) // existing SyncEntry
				.mockResolvedValueOnce(null); // existing Deletion check

			mockDb.execute
				.mockResolvedValueOnce([]) // updatedEntries
				.mockResolvedValueOnce([]) // loadedDeletions
				.mockResolvedValueOnce(undefined) // delete from SyncEntry
				.mockResolvedValueOnce(undefined) // insert into Deletion
				.mockResolvedValueOnce(undefined); // update Session lastSync

			const res = await syncController.sync(personalScope, "valid-token", 0, undefined, [
				{
					syncIdHash: "proj-deleted-1",
					table: PROJECT_TABLE,
					deleteDate: 1200,
				},
			]);

			expect(res.success).toBe(true);
			expect(mockDb.deleteFrom).toHaveBeenCalledWith("SyncEntry");
			expect(mockDb.insertInto).toHaveBeenCalledWith("Deletion");
			expect(mockDb.values).toHaveBeenCalledWith(
				expect.objectContaining({
					userId: 1,
					teamId: null,
					tableName: PROJECT_TABLE,
					syncIdHash: "proj-deleted-1",
					deleteDate: 1200,
					projectIdHash: "parent-project",
				})
			);
		});

		it("should not delete loaded Deletion entries during sync", async () => {
			const deletion = {
				deletionId: 42,
				userId: 1,
				syncIdHash: "proj-del-hash",
				tableName: PROJECT_TABLE,
				deleteDate: 1000,
				syncDate: 1500,
				syncOrderId: 1500,
			};

			mockDb.executeTakeFirst.mockResolvedValueOnce({ expires: Date.now() + 1000 * 60 * 60 }); // session check

			mockDb.execute
				.mockResolvedValueOnce([]) // updatedEntries
				.mockResolvedValueOnce([deletion]) // loadedDeletions
				.mockResolvedValueOnce(undefined); // update Session lastSync

			const res = await syncController.sync(personalScope, "valid-token", 1000);

			expect(res.success).toBe(true);
			expect(mockDb.deleteFrom).not.toHaveBeenCalledWith("Deletion");
		});
	});

	describe("deleteOldDeletions", () => {
		it("should delete Deletion entries synced more than DELETION_RETENTION_MONTHS months ago", async () => {
			const now = new Date(2026, 10, 7, 0, 0);
			vi.useFakeTimers();
			vi.setSystemTime(now);
			try {
				mockDb.execute.mockResolvedValueOnce(undefined);

				await syncService.deleteOldDeletions();

				expect(mockDb.deleteFrom).toHaveBeenCalledWith("Deletion");
				expect(mockDb.where).toHaveBeenCalledWith(
					"syncDate",
					"<",
					new Date(2026, 10 - DELETION_RETENTION_MONTHS, 7, 0, 0).getTime()
				);
			} finally {
				vi.useRealTimers();
			}
		});
	});
});
