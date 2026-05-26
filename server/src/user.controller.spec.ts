import { Test, TestingModule } from "@nestjs/testing";
import * as bcrypt from "bcrypt";
import { UserController } from "./user.controller";
import { UserService } from "./user.service";

describe("UserController", () => {
	let userController: UserController;
	describe("Login (integration)", () => {
		let mockDb: any;
		
		beforeEach(async () => {
			mockDb = {
				selectFrom: jest.fn().mockReturnThis(),
				selectAll: jest.fn().mockReturnThis(),
				where: jest.fn().mockReturnThis(),
				executeTakeFirst: jest.fn(),
				insertInto: jest.fn().mockReturnThis(),
				values: jest.fn().mockReturnThis(),
				execute: jest.fn(),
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
		
		it("should return error if username or password missing", async () => {
			const res1 = await userController.login({});
			expect(res1.success).toBe(false);
			expect(res1.message).toBe("Username and password are required");
			
			const res2 = await userController.login({ username: "test" });
			expect(res2.success).toBe(false);
			expect(res2.message).toBe("Username and password are required");
		});
		
		it("should return error if user not found", async () => {
			mockDb.executeTakeFirst.mockResolvedValue(null);
			const res = await userController.login({ username: "test", password: "password" });
			expect(res.success).toBe(false);
			expect(res.message).toBe("Invalid username or password");
		});
		
		it("should return error if password incorrect", async () => {
			const hashedPassword = await bcrypt.hash("correct_password", 10);
			mockDb.executeTakeFirst.mockResolvedValue({
				userId: 1,
				userName: "test",
				password: hashedPassword,
			});
			
			const res = await userController.login({ username: "test", password: "wrong_password" });
			expect(res.success).toBe(false);
			expect(res.message).toBe("Invalid username or password");
		});
		
		it("should return success if login valid", async () => {
			const password = "correct_password";
			const hashedPassword = await bcrypt.hash(password, 10);
			mockDb.executeTakeFirst.mockResolvedValue({
				userId: 1,
				userName: "test",
				password: hashedPassword,
			});
			mockDb.execute.mockResolvedValue(undefined);
			
			const res = await userController.login({ username: "test", password: password, description: "test session" });
			expect(res.success).toBe(true);
			expect(res.userId).toBe(1);
			expect(res.token).toBeDefined();
			expect(mockDb.insertInto).toHaveBeenCalledWith("Session");
			expect(mockDb.values).toHaveBeenCalledWith(expect.objectContaining({
				userId: 1,
				description: "test session",
				token: res.token,
				expires: expect.any(Number),
			}));
		});
	});
	
	describe("Register (integration)", () => {
		let mockDb: any;
		
		beforeEach(async () => {
			mockDb = {
				insertInto: jest.fn().mockReturnThis(),
				values: jest.fn().mockReturnThis(),
				execute: jest.fn(),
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
		
		it("should return error if username or password missing", async () => {
			const res1 = await userController.register({});
			expect(res1.success).toBe(false);
			expect(res1.message).toContain("required");
			
			const res2 = await userController.register({ username: "testuser" });
			expect(res2.success).toBe(false);
			expect(res2.message).toContain("required");
		});
		
		it("should return error if username too short", async () => {
			const res = await userController.register({ username: "test", password: "password123" });
			expect(res.success).toBe(false);
			expect(res.message).toContain("at least 5 characters");
		});
		
		it("should return error if username has special characters", async () => {
			const res = await userController.register({ username: "user!", password: "password123" });
			expect(res.success).toBe(false);
			expect(res.message).toContain("no special characters");
		});
		
		it("should return error if password too short", async () => {
			const res = await userController.register({ username: "testuser", password: "pass" });
			expect(res.success).toBe(false);
			expect(res.message).toContain("at least 8 characters");
		});
		
		it("should return success if registration valid", async () => {
			mockDb.execute.mockResolvedValue(undefined);
			const res = await userController.register({ username: "testuser", password: "password123" });
			expect(res.success).toBe(true);
			expect(mockDb.insertInto).toHaveBeenCalledWith("User");
			expect(mockDb.values).toHaveBeenCalled();
			const values = mockDb.values.mock.calls[0][0];
			expect(values.userName).toBe("testuser");
			expect(values.password).not.toBe("password123"); // Should be hashed
		});
	});

	describe("Confirm Session (integration)", () => {
		let mockDb: any;
		
		beforeEach(async () => {
			mockDb = {
				selectFrom: jest.fn().mockReturnThis(),
				selectAll: jest.fn().mockReturnThis(),
				where: jest.fn().mockReturnThis(),
				executeTakeFirst: jest.fn(),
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
			const res1 = await (userController as any).confirm_session({});
			expect(res1.success).toBe(false);
			expect(res1.message).toBe("userId and token are required");
			
			const res2 = await (userController as any).confirm_session({ userId: 1 });
			expect(res2.success).toBe(false);
			expect(res2.message).toBe("userId and token are required");
			
			const res3 = await (userController as any).confirm_session({ token: "token" });
			expect(res3.success).toBe(false);
			expect(res3.message).toBe("userId and token are required");
		});
		
		it("should return false if session not found", async () => {
			mockDb.executeTakeFirst.mockResolvedValue(null);
			const res = await (userController as any).confirm_session({ userId: 1, token: "token" });
			expect(res.success).toBe(false);
		});
		
		it("should return false if session expired", async () => {
			mockDb.executeTakeFirst.mockResolvedValue({
				userId: 1,
				token: "token",
				expires: Date.now() - 1000, // 1 second ago
			});
			const res = await (userController as any).confirm_session({ userId: 1, token: "token" });
			expect(res.success).toBe(false);
		});
		
		it("should return true if session valid", async () => {
			mockDb.executeTakeFirst.mockResolvedValue({
				userId: 1,
				token: "token",
				expires: Date.now() + 10000, // 10 seconds from now
			});
			const res = await (userController as any).confirm_session({ userId: 1, token: "token" });
			expect(res.success).toBe(true);
		});
	});
});