import { Test, TestingModule } from "@nestjs/testing";
import * as bcrypt from "bcrypt";
import { LoginController } from "./login.controller";
import { UserService } from "./user.service";

describe("Login (integration)", () => {
	let loginController: LoginController;
	let mockDb: any;

	beforeEach(async () => {
		mockDb = {
			selectFrom: jest.fn().mockReturnThis(),
			selectAll: jest.fn().mockReturnThis(),
			where: jest.fn().mockReturnThis(),
			executeTakeFirst: jest.fn(),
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
		const res1 = await loginController.login({});
		expect(res1.success).toBe(false);
		expect(res1.message).toBe("Username and password are required");

		const res2 = await loginController.login({ username: "test" });
		expect(res2.success).toBe(false);
		expect(res2.message).toBe("Username and password are required");
	});

	it("should return error if user not found", async () => {
		mockDb.executeTakeFirst.mockResolvedValue(null);
		const res = await loginController.login({ username: "test", password: "password" });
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

		const res = await loginController.login({ username: "test", password: "wrong_password" });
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

		const res = await loginController.login({ username: "test", password: password });
		expect(res.success).toBe(true);
		expect(res.userId).toBe(1);
	});
});
