import { describe, it, expect, beforeEach, vi } from "vitest";
import { Test, TestingModule } from "@nestjs/testing";
import { SyncController } from "./sync.controller";
import { createPayloadMap, DELETION_RETENTION_MONTHS, SyncService } from "./sync.service";
import { UserService } from "./user.service";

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
			deleteFrom: vi.fn().mockReturnThis(),
			transaction: vi.fn(() => ({ execute: (callback: (trx: any) => unknown) => callback(mockDb) })),
		};

		const module: TestingModule = await Test.createTestingModule({
			controllers: [SyncController],
			providers: [
				SyncService,
				UserService,
				{
					provide: "DATABASE_CONNECTION",
					useValue: mockDb,
				},
			],
		}).compile();

		syncController = module.get<SyncController>(SyncController);
		syncService = module.get<SyncService>(SyncService);
	});

	describe("Authentication & Permission", () => {
		it("should return errorNoPermission if userId or token is missing", async () => {
			const res1 = await syncController.sync({});
			expect(res1.success).toBe(false);
			expect(res1.message).toBe("errorNoPermission");

			const res2 = await syncController.sync({ userId: 1 });
			expect(res2.success).toBe(false);
			expect(res2.message).toBe("errorNoPermission");

			const res3 = await syncController.sync({ token: "valid-token" });
			expect(res3.success).toBe(false);
			expect(res3.message).toBe("errorNoPermission");
		});

		it("should return errorNoPermission if session does not exist", async () => {
			mockDb.executeTakeFirst.mockResolvedValue(null);

			const res = await syncController.sync({
				userId: 1,
				token: "invalid-token",
			});
			expect(res.success).toBe(false);
			expect(res.message).toBe("errorNoPermission");
		});

		it("should return errorNoPermission if session has expired", async () => {
			mockDb.executeTakeFirst.mockResolvedValue({
				expires: Date.now() - 1000 * 60,
			});

			const res = await syncController.sync({
				userId: 1,
				token: "expired-token",
			});
			expect(res.success).toBe(false);
			expect(res.message).toBe("errorNoPermission");
		});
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
				.mockResolvedValueOnce({ expires: Date.now() + 1000 * 60 * 60 }) // session check
				.mockResolvedValueOnce(null); // existing SyncEntry check

			const payload = {
				syncIdHash: "proj-1",
				name: "Project 1",
				lastChange: 1000,
			};

			mockDb.execute
				.mockResolvedValueOnce([]) // loadedDeletions
				.mockResolvedValueOnce([
					{
						payload: JSON.stringify(payload),
						tableName: "projects",
					},
				]) // updatedEntries
				.mockResolvedValueOnce(undefined) // insert SyncEntry
				.mockResolvedValueOnce(undefined); // update Session lastSync

			const res = await syncController.sync({
				userId: 1,
				token: "valid-token",
				lastSync: 0,
				updates: {
					projects: [payload],
				},
			});

			expect(res.success).toBe(true);
			expect(mockDb.insertInto).toHaveBeenCalledWith("SyncEntry");
			expect(mockDb.values).toHaveBeenCalledWith(
				expect.objectContaining({
					syncIdHash: "proj-1",
					userId: 1,
					tableName: "projects",
					lastChange: 1000,
					payload: JSON.stringify(payload),
				})
			);
			const expectedUpdates = createPayloadMap();
			expectedUpdates.projects.push(JSON.stringify(payload));
			expect(res.data).toEqual({
				updates: expectedUpdates,
				deletions: [],
			});
		});

		it("should update existing SyncEntry when new lastChange is newer", async () => {
			mockDb.executeTakeFirst
				.mockResolvedValueOnce({ expires: Date.now() + 1000 * 60 * 60 }) // session check
				.mockResolvedValueOnce({
					syncIdHash: "proj-1",
					lastChange: 1000,
					payload: JSON.stringify({ syncIdHash: "proj-1", lastChange: 1000 }),
				}); // existing SyncEntry check

			const payload = {
				syncIdHash: "proj-1",
				name: "Updated Project",
				lastChange: 2000,
			};

			mockDb.execute
				.mockResolvedValueOnce([]) // loadedDeletions
				.mockResolvedValueOnce([
					{ payload: JSON.stringify(payload), tableName: "projects" },
				]) // updatedEntries
				.mockResolvedValueOnce(undefined) // update SyncEntry
				.mockResolvedValueOnce(undefined); // update Session lastSync

			const res = await syncController.sync({
				userId: 1,
				token: "valid-token",
				lastSync: 0,
				updates: {
					projects: [payload],
				},
			});

			expect(res.success).toBe(true);
			expect(mockDb.updateTable).toHaveBeenCalledWith("SyncEntry");
			expect(mockDb.set).toHaveBeenCalledWith(
				expect.objectContaining({
					userId: 1,
					tableName: "projects",
					lastChange: 2000,
					payload: JSON.stringify(payload),
				})
			);
		});

		it("should NOT update existing SyncEntry when incoming lastChange is older or equal", async () => {
			mockDb.executeTakeFirst
				.mockResolvedValueOnce({ expires: Date.now() + 1000 * 60 * 60 }) // session
				.mockResolvedValueOnce({
					syncIdHash: "proj-1",
					lastChange: 3000,
					payload: JSON.stringify({ syncIdHash: "proj-1", lastChange: 3000 }),
				}); // existing SyncEntry has lastChange 3000

			const payload = {
				syncIdHash: "proj-1",
				name: "Older Project",
				lastChange: 2000,
			};

			mockDb.execute
				.mockResolvedValueOnce([]) // loadedDeletions
				.mockResolvedValueOnce([]) // updatedEntries
				.mockResolvedValueOnce(undefined); // update Session lastSync

			const res = await syncController.sync({
				userId: 1,
				token: "valid-token",
				lastSync: 0,
				updates: {
					projects: [payload],
				},
			});

			expect(res.success).toBe(true);
			expect(mockDb.updateTable).toHaveBeenCalledWith("Session");
			expect(mockDb.updateTable).not.toHaveBeenCalledWith("SyncEntry");
			expect(mockDb.insertInto).not.toHaveBeenCalledWith("SyncEntry");
		});

		it("should query and return payload of entries and deletions where syncDate is newer than lastSync", async () => {
			mockDb.executeTakeFirst.mockResolvedValueOnce({
				expires: Date.now() + 1000 * 60 * 60,
			}); // session

			const sampleDeletions = [
				{
					deletionId: 1,
					userId: 1,
					syncIdHash: "del-hash-1",
					tableName: "projects",
					deleteDate: 1600,
					syncDate: 1700,
				},
			];

			const sampleEntries = [
				{
					payload: JSON.stringify({ syncIdHash: "proj-1", lastChange: 2000 }),
					tableName: "projects",
				},
				{
					payload: JSON.stringify({ syncIdHash: "tb-1", lastChange: 3000 }),
					tableName: "timeblocks",
				},
			];

			mockDb.execute
				.mockResolvedValueOnce(sampleDeletions) // loadedDeletions
				.mockResolvedValueOnce(sampleEntries) // updatedEntries
				.mockResolvedValueOnce(undefined); // update Session lastSync

			const res = await syncController.sync({
				userId: 1,
				token: "valid-token",
				lastSync: 1500,
			});

			expect(res.success).toBe(true);
			expect(mockDb.selectFrom).toHaveBeenCalledWith("Deletion");
			expect(mockDb.selectFrom).toHaveBeenCalledWith("SyncEntry");
			expect(mockDb.where).toHaveBeenCalledWith("userId", "=", 1);
			expect(mockDb.where).toHaveBeenCalledWith("syncDate", ">", 1500);

			const expectedUpdates = createPayloadMap();
			expectedUpdates.projects.push(sampleEntries[0].payload);
			expectedUpdates.timeblocks.push(sampleEntries[1].payload);

			expect(res.data).toEqual({
				updates: expectedUpdates,
				deletions: sampleDeletions,
			});
		});

		it("should process deletions from SyncRequest: delete from SyncEntry and insert into Deletion", async () => {
			mockDb.executeTakeFirst
				.mockResolvedValueOnce({ expires: Date.now() + 1000 * 60 * 60 }) // session
				.mockResolvedValueOnce({ projectIdHash: "proj-1", overrideFor: "recurring-1" }) // deleted SyncEntry
				.mockResolvedValueOnce(null); // existing Deletion check

			mockDb.execute
				.mockResolvedValueOnce([]) // loadedDeletions
				.mockResolvedValueOnce([]) // updatedEntries
				.mockResolvedValueOnce(undefined) // delete from SyncEntry
				.mockResolvedValueOnce(undefined) // update syncDate of the overridden timeblock
				.mockResolvedValueOnce(undefined) // insert into Deletion
				.mockResolvedValueOnce(undefined); // update Session lastSync

			const res = await syncController.sync({
				userId: 1,
				token: "valid-token",
				lastSync: 0,
				deletions: [
					{
						syncIdHash: "proj-deleted-1",
						table: "projects",
						deleteDate: 1200,
					},
				],
			});

			expect(res.success).toBe(true);
			expect(mockDb.deleteFrom).toHaveBeenCalledWith("SyncEntry");
			expect(mockDb.insertInto).toHaveBeenCalledWith("Deletion");
			expect(mockDb.values).toHaveBeenCalledWith(
				expect.objectContaining({
					userId: 1,
					tableName: "projects",
					syncIdHash: "proj-deleted-1",
					deleteDate: 1200,
					projectIdHash: "proj-1",
				})
			);
			// The overridden timeblock changes as well, as the override was part of its CalDAV resource
			expect(mockDb.updateTable).toHaveBeenCalledWith("SyncEntry");
			expect(mockDb.where).toHaveBeenCalledWith("syncIdHash", "=", "recurring-1");
		});

		it("should not delete loaded Deletion entries during sync", async () => {
			const deletion = {
				deletionId: 42,
				userId: 1,
				syncIdHash: "proj-del-hash",
				tableName: "projects",
				deleteDate: 1000,
				syncDate: 1500,
			};

			mockDb.executeTakeFirst.mockResolvedValueOnce({ expires: Date.now() + 1000 * 60 * 60 }); // session check

			mockDb.execute
				.mockResolvedValueOnce([deletion]) // loadedDeletions
				.mockResolvedValueOnce([]) // updatedEntries
				.mockResolvedValueOnce(undefined); // update Session lastSync

			const res = await syncController.sync({
				userId: 1,
				token: "valid-token",
				lastSync: 1000,
			});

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
