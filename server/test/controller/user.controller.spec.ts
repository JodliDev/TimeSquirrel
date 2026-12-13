import { describe, beforeEach, vi } from "vitest";
import { Test, TestingModule } from "@nestjs/testing";
import { UserController } from "../../src/controller/user.controller";
import { UserService } from "../../src/services/user.service";
import { PaymentService } from "../../src/services/payment.service";
import { RevenueCatService } from "../../src/services/revenue-cat.service";
import { IpThrottlerGuard } from "../../src/auth/ip-throttler.guard";

describe("UserController", () => {
	let userController: UserController;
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
					PaymentService,
					RevenueCatService,
					{
						provide: "DATABASE_CONNECTION",
						useValue: mockDb,
					},
				],
			})
				// The limits per IP are tested in ip-limit.e2e-spec.ts
				.overrideGuard(IpThrottlerGuard).useValue({ canActivate: () => true })
				.compile();
			
			userController = module.get<UserController>(UserController);
		});
	});
});