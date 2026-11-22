import { describe, it, expect, beforeEach, vi } from "vitest";
import { Test, TestingModule } from "@nestjs/testing";
import { UserController } from "./user.controller";
import { UserService } from "./user.service";

describe("UserController", () => {
	let userController: UserController;
	describe("Login (integration)", () => {
		let mockDb: any;
		
		beforeEach(async () => {
			mockDb = {
				selectFrom: vi.fn().mockReturnThis(),
				selectAll: vi.fn().mockReturnThis(),
				where: vi.fn().mockReturnThis(),
				executeTakeFirst: vi.fn(),
				insertInto: vi.fn().mockReturnThis(),
				values: vi.fn().mockReturnThis(),
				execute: vi.fn(),
			};
			
			const module: TestingModule = await Test.createTestingModule({
				controllers: [UserController],
				providers: [
					UserService,
					{
						provide: "DATABASE_CONNECTION",
						useValue: mockDb,
					},
				],
			}).compile();
			
			userController = module.get<UserController>(UserController);
		});
	});
	
	describe("Register (integration)", () => {
		let mockDb: any;
		
		beforeEach(async () => {
			mockDb = {
				insertInto: vi.fn().mockReturnThis(),
				values: vi.fn().mockReturnThis(),
				execute: vi.fn(),
			};
			
			const module: TestingModule = await Test.createTestingModule({
				controllers: [UserController],
				providers: [
					UserService,
					{
						provide: "DATABASE_CONNECTION",
						useValue: mockDb,
					},
				],
			}).compile();
			
			userController = module.get<UserController>(UserController);
		});
	});

	describe("Confirm Session (integration)", () => {
		let mockDb: any;
		
		beforeEach(async () => {
			mockDb = {
				selectFrom: vi.fn().mockReturnThis(),
				select: vi.fn().mockReturnThis(),
				where: vi.fn().mockReturnThis(),
				executeTakeFirst: vi.fn(),
			};
			
			const module: TestingModule = await Test.createTestingModule({
				controllers: [UserController],
				providers: [
					UserService,
					{
						provide: "DATABASE_CONNECTION",
						useValue: mockDb,
					},
				],
			}).compile();
			
			userController = module.get<UserController>(UserController);
		});
		
		it("should return error if userId or token missing", async () => {
			const res1 = await userController.confirmSession({});
			expect(res1.success).toBe(false);
			expect(res1.message).toBe("userIdAndTokenRequired");
			
			const res2 = await userController.confirmSession({ userId: 1 });
			expect(res2.success).toBe(false);
			expect(res2.message).toBe("userIdAndTokenRequired");
			
			const res3 = await userController.confirmSession({ token: "token" });
			expect(res3.success).toBe(false);
			expect(res3.message).toBe("userIdAndTokenRequired");
		});
		
		it("should return false if session not found", async () => {
			mockDb.executeTakeFirst.mockResolvedValue(null);
			const res = await userController.confirmSession({ userId: 1, token: "token" });
			expect(res.success).toBe(false);
		});
		
		it("should return false if session expired", async () => {
			mockDb.executeTakeFirst.mockResolvedValue({
				userId: 1,
				token: "token",
				expires: Date.now() - 1000, // 1 second ago
			});
			const res = await userController.confirmSession({ userId: 1, token: "token" });
			expect(res.success).toBe(false);
		});
		
		it("should return true if session valid", async () => {
			mockDb.executeTakeFirst.mockResolvedValue({
				userId: 1,
				token: "token",
				expires: Date.now() + 10000, // 10 seconds from now
			});
			const res = await userController.confirmSession({ userId: 1, token: "token" });
			expect(res.success).toBe(true);
		});
	});
});