import { Test, TestingModule } from "@nestjs/testing";
import { SyncController } from "./sync.controller";
import { createPayloadMap, SyncService } from "./sync.service";

describe("SyncController", () => {
	let syncController: SyncController;
	let mockDb: any;

	beforeEach(async () => {
		mockDb = {
			selectFrom: jest.fn().mockReturnThis(),
			selectAll: jest.fn().mockReturnThis(),
			select: jest.fn().mockReturnThis(),
			where: jest.fn().mockReturnThis(),
			executeTakeFirst: jest.fn(),
			execute: jest.fn(),
			insertInto: jest.fn().mockReturnThis(),
			values: jest.fn().mockReturnThis(),
			updateTable: jest.fn().mockReturnThis(),
			set: jest.fn().mockReturnThis(),
			orderBy: jest.fn().mockReturnThis(),
		};

		const module: TestingModule = await Test.createTestingModule({
			controllers: [SyncController],
			providers: [
				SyncService,
				{
					provide: "DATABASE_CONNECTION",
					useValue: mockDb,
				},
			],
		}).compile();

		syncController = module.get<SyncController>(SyncController);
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
			// Default valid session for sync operation tests
			mockDb.executeTakeFirst.mockImplementation(async () => {
				return { expires: Date.now() + 1000 * 60 * 60 };
			});
			mockDb.execute.mockResolvedValue([]);
		});

		it("should insert new SyncPayload entry when syncIdHash does not exist", async () => {
			// First call to executeTakeFirst is session check, second is checking existing entry
			mockDb.executeTakeFirst
				.mockResolvedValueOnce({ expires: Date.now() + 1000 * 60 * 60 }) // session
				.mockResolvedValueOnce(null); // existing SyncEntry not found

			const payload = {
				syncIdHash: "proj-1",
				name: "Project 1",
				lastChange: 1000,
			};

			mockDb.execute
				.mockResolvedValueOnce([
					{
						payload: JSON.stringify(payload),
						tableName: "project",
					},
				]) // query execution
				.mockResolvedValueOnce(undefined); // insert execution

			const res = await syncController.sync({
				userId: 1,
				token: "valid-token",
				lastSync: 0,
				updates: {
					project: [payload],
				},
			});

			expect(res.success).toBe(true);
			expect(mockDb.insertInto).toHaveBeenCalledWith("SyncEntry");
			expect(mockDb.values).toHaveBeenCalledWith(
				expect.objectContaining({
					syncIdHash: "proj-1",
					userId: 1,
					tableName: "project",
					lastChange: 1000,
					payload: JSON.stringify(payload),
				})
			);
			const output = createPayloadMap();
			output.project.push(JSON.stringify(payload));
			expect(res.data).toEqual(output);
		});

		it("should update existing SyncEntry when new lastChange is newer", async () => {
			mockDb.executeTakeFirst
				.mockResolvedValueOnce({ expires: Date.now() + 1000 * 60 * 60 }) // session
				.mockResolvedValueOnce({
					syncIdHash: "proj-1",
					lastChange: 1000,
					payload: JSON.stringify({ syncIdHash: "proj-1", lastChange: 1000 }),
				}); // existing SyncEntry found with older lastChange

			const payload = {
				syncIdHash: "proj-1",
				name: "Updated Project",
				lastChange: 2000,
			};

			mockDb.execute
				.mockResolvedValueOnce(undefined) // update execution
				.mockResolvedValueOnce([
					{ payload: JSON.stringify(payload) },
				]); // query execution

			const res = await syncController.sync({
				userId: 1,
				token: "valid-token",
				lastSync: 0,
				updates: {
					project: [payload],
				},
			});

			expect(res.success).toBe(true);
			expect(mockDb.updateTable).toHaveBeenCalledWith("SyncEntry");
			expect(mockDb.set).toHaveBeenCalledWith(
				expect.objectContaining({
					userId: 1,
					tableName: "project",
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

			mockDb.execute.mockResolvedValueOnce([]);

			const res = await syncController.sync({
				userId: 1,
				token: "valid-token",
				lastSync: 0,
				updates: {
					project: [payload],
				},
			});

			expect(res.success).toBe(true);
			expect(mockDb.updateTable).not.toHaveBeenCalled();
			expect(mockDb.insertInto).not.toHaveBeenCalled();
		});

		it("should query and return payload of entries where lastSync is newer than provided lastSync", async () => {
			mockDb.executeTakeFirst.mockResolvedValueOnce({
				expires: Date.now() + 1000 * 60 * 60,
			}); // session

			const samplePayloads = [
				JSON.stringify({ syncIdHash: "proj-1", lastChange: 2000 }),
				JSON.stringify({ syncIdHash: "tb-1", lastChange: 3000 }),
			];

			mockDb.execute.mockResolvedValueOnce(
				samplePayloads.map((payload) => ({ payload }))
			);

			const res = await syncController.sync({
				userId: 1,
				token: "valid-token",
				lastSync: 1500,
			});

			expect(res.success).toBe(true);
			expect(mockDb.selectFrom).toHaveBeenCalledWith("SyncEntry");
			expect(mockDb.where).toHaveBeenCalledWith("userId", "=", 1);
			expect(mockDb.where).toHaveBeenCalledWith("lastSync", ">", 1500);
			expect(res.data).toEqual(samplePayloads);
		});
	});
});
