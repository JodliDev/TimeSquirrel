import { Test, TestingModule } from '@nestjs/testing';
import { AppController } from '../src/app.controller';
import { AppService } from '../src/app.service';
import * as bcrypt from 'bcrypt';

describe('Login (integration)', () => {
	let appController: AppController;
	let mockDb: any;

	beforeEach(async () => {
		mockDb = {
			selectFrom: jest.fn().mockReturnThis(),
			selectAll: jest.fn().mockReturnThis(),
			where: jest.fn().mockReturnThis(),
			executeTakeFirst: jest.fn(),
		};

		const module: TestingModule = await Test.createTestingModule({
			controllers: [AppController],
			providers: [
				AppService,
				{
					provide: 'DATABASE_CONNECTION',
					useValue: mockDb,
				},
			],
		}).compile();

		appController = module.get<AppController>(AppController);
	});

	it('should return error if username or password missing', async () => {
		const res1 = await appController.login({});
		expect(res1.success).toBe(false);
		expect(res1.message).toBe('Username and password are required');

		const res2 = await appController.login({ username: 'test' });
		expect(res2.success).toBe(false);
		expect(res2.message).toBe('Username and password are required');
	});

	it('should return error if user not found', async () => {
		mockDb.executeTakeFirst.mockResolvedValue(null);
		const res = await appController.login({ username: 'test', password: 'password' });
		expect(res.success).toBe(false);
		expect(res.message).toBe('Invalid username or password');
	});

	it('should return error if password incorrect', async () => {
		const hashedPassword = await bcrypt.hash('correct_password', 10);
		mockDb.executeTakeFirst.mockResolvedValue({
			userId: 1,
			userName: 'test',
			password: hashedPassword,
		});

		const res = await appController.login({ username: 'test', password: 'wrong_password' });
		expect(res.success).toBe(false);
		expect(res.message).toBe('Invalid username or password');
	});

	it('should return success if login valid', async () => {
		const password = 'correct_password';
		const hashedPassword = await bcrypt.hash(password, 10);
		mockDb.executeTakeFirst.mockResolvedValue({
			userId: 1,
			userName: 'test',
			password: hashedPassword,
		});

		const res = await appController.login({ username: 'test', password: password });
		expect(res.success).toBe(true);
		expect(res.message).toBe('Login successful');
		expect(res.user.userName).toBe('test');
	});
});
