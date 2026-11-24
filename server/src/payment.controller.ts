import { Body, Controller, Inject, Post, UseGuards } from "@nestjs/common";
import { PaymentService } from "./payment.service";
import { SessionGuard } from "./auth/session.guard";
import { CurrentUserId } from "./auth/user.decorator";

/** Payments of the cloud sync. Accessible without payment, so that locked users can unlock the sync */
@Controller()
export class PaymentController {
	@Inject(PaymentService)
	private readonly paymentService: PaymentService;

	constructor(paymentService: PaymentService) {
		this.paymentService = paymentService;
	}

	/** Called after a subscription of the cloud sync was bought or restored in [shop] */
	@UseGuards(SessionGuard)
	@Post("api/payment/confirmCloudPayment")
	async cloudSync(
		@CurrentUserId() userId: number,
		@Body("shop") shop?: string,
	) {
		return this.paymentService.confirmCloudPayment(userId, shop);
	}
}
