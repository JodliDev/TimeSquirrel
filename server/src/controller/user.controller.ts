import { Body, Controller, Post, Inject, UseGuards } from "@nestjs/common";
import { UserService } from "../services/user.service";
import { SessionGuard } from "../auth/session.guard";
import { CurrentScope, CurrentUserId } from "../auth/user.decorator";
import { PaymentService } from "../services/payment.service";
import { UserScope } from "../auth/scope";
import { IpLimit } from "../auth/ip-throttler.guard";

@Controller("api/user")
export class UserController {
	@Inject(UserService)
	private readonly userService: UserService;
	
	@Inject(PaymentService)
	private readonly paymentService: PaymentService;
	
	constructor(userService: UserService, paymentService: PaymentService) {
		this.userService = userService;
		this.paymentService = paymentService;
	}
	
	@IpLimit(5, 60 * 60 * 1000)
	@Post("createUser")
	async createUser(@Body() body: { description?: string }) {
		return this.userService.createUser(body.description);
	}
	
	
	@UseGuards(SessionGuard)
	@Post("saveSyncEmail")
	async saveSyncEmail(
		@CurrentUserId() userId: number,
		@Body("email") email?: string
	) {
		return this.userService.saveEmail(userId, email);
	}
	
	/** Sets the label that is shown to the other members of a team */
	@UseGuards(SessionGuard)
	@Post("setUserLabel")
	async setUserLabel(
		@CurrentUserId() userId: number,
		@Body("userLabel") userLabel?: string
	) {
		return this.userService.setUserLabel(userId, userLabel);
	}
	
	/**
	 * Applies the subscription of the RevenueCat app user id [purchaseId] (bought in [shop]) to the user.
	 * Accessible without payment, so that locked users can unlock the sync
	 */
	@UseGuards(SessionGuard)
	@Post("setPurchaseId")
	async setPurchaseId(
		@CurrentUserId() userId: number,
		@Body("purchaseId") purchaseId?: unknown,
		@Body("shop") shop?: unknown,
	) {
		return this.paymentService.setUserPurchaseId(userId, purchaseId, shop);
	}
	
	/** The purchase ids of the user and its team (see setPurchaseId) */
	@UseGuards(SessionGuard)
	@Post("getPurchaseIds")
	async getPurchaseIds(@CurrentScope() scope: UserScope) {
		return this.paymentService.getPurchaseIds(scope);
	}
}
