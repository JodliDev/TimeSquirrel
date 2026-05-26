import { Test, TestingModule } from "@nestjs/testing";
import { LoginController } from "./login.controller";
import { UserService } from "./user.service";

describe("Register (integration)", () => {
	let loginController: LoginController;
	let mockDb: any;
	
	beforeEach(async () => {
		mockDb = {
			insertInto: jest.fn().mockReturnThis(),
			values: jest.fn().mockReturnThis(),
			execute: jest.fn(),
		};
		
		const module: TestingModule = await Test.createTestingModule({
			controllers: [LoginController],
			providers: [
				UserService,
				{
					provide: "DATABASE_CONNECTION",
					useValue: mockDb,
				},
			],
		}).compile();
		
		loginController = module.get<LoginController>(LoginController);
	});
	
	it("should return error if username or password missing", async () => {
		const res1 = await loginController.register({});
		expect(res1.success).toBe(false);
		expect(res1.message).toContain("required");
		
		const res2 = await loginController.register({ username: "testuser" });
		expect(res2.success).toBe(false);
		expect(res2.message).toContain("required");
	});
	
	it("should return error if username too short", async () => {
		const res = await loginController.register({ username: "test", password: "password123" });
		expect(res.success).toBe(false);
		expect(res.message).toContain("at least 5 characters");
	});
	
	it("should return error if username has special characters", async () => {
		const res = await loginController.register({ username: "user!", password: "password123" });
		expect(res.success).toBe(false);
		expect(res.message).toContain("no special characters");
	});
	
	it("should return error if password too short", async () => {
		const res = await loginController.register({ username: "testuser", password: "pass" });
		expect(res.success).toBe(false);
		expect(res.message).toContain("at least 8 characters");
	});
	
	it("should return success if registration valid", async () => {
		mockDb.execute.mockResolvedValue(undefined);
		const res = await loginController.register({ username: "testuser", password: "password123" });
		expect(res.success).toBe(true);
		expect(mockDb.insertInto).toHaveBeenCalledWith("User");
		expect(mockDb.values).toHaveBeenCalled();
		const values = mockDb.values.mock.calls[0][0];
		expect(values.userName).toBe("testuser");
		expect(values.password).not.toBe("password123"); // Should be hashed
	});
});
