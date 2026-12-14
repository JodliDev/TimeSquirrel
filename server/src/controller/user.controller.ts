import { Body, Controller, Post, Inject, UseGuards } from "@nestjs/common";
import { UserService } from "../services/user.service";
import { SessionGuard } from "../auth/session.guard";
import { CurrentScope, CurrentToken, CurrentUserId } from "../auth/user.decorator";
import { PaymentService } from "../services/payment.service";
import { UserScope } from "../auth/scope";
import { IpLimit } from "../auth/ip-throttler.guard";

@Controller()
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
	@Post("api/createUser")
	async createUser(@Body() body: { description?: string }) {
		return this.userService.createUser(body.description);
	}
	
	
	@UseGuards(SessionGuard)
	@Post("api/saveSyncEmail")
	async saveSyncEmail(
		@CurrentUserId() userId: number,
		@Body("email") email?: string
	) {
		return this.userService.saveEmail(userId, email);
	}
	
	/** Sets the label that is shown to the other members of a team */
	@UseGuards(SessionGuard)
	@Post("api/setUserLabel")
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
	@Post("api/setPurchaseId")
	async setPurchaseId(
		@CurrentUserId() userId: number,
		@Body("purchaseId") purchaseId?: unknown,
		@Body("shop") shop?: unknown,
	) {
		return this.paymentService.setUserPurchaseId(userId, purchaseId, shop);
	}
	
	/** The purchase ids of the user and its team (see setPurchaseId) */
	@UseGuards(SessionGuard)
	@Post("api/getPurchaseIds")
	async getPurchaseIds(@CurrentScope() scope: UserScope) {
		return this.paymentService.getPurchaseIds(scope);
	}
	
	// Not below /caldav, which is handled by CalDavServer
	@UseGuards(SessionGuard)
	@Post("api/caldavSessions/list")
	async listCalDavSessions(@CurrentUserId() userId: number) {
		return this.userService.listCalDavSessions(userId);
	}
	
	@UseGuards(SessionGuard)
	@Post("api/caldavSessions/create")
	async createCalDavSession(
		@CurrentUserId() userId: number,
		@Body("description") description?: string
	) {
		return this.userService.createCalDavSession(userId, description);
	}
	
	@UseGuards(SessionGuard)
	@Post("api/caldavSessions/delete")
	async deleteCalDavSession(
		@CurrentUserId() userId: number,
		@Body("sessionId") sessionId?: number
	) {
		return this.userService.deleteSession(userId, sessionId, true);
	}
	
	@UseGuards(SessionGuard)
	@Post("api/sessions/list")
	async listDeviceSessions(
		@CurrentUserId() userId: number,
		@CurrentToken() token: string
	) {
		return this.userService.listDeviceSessions(userId, token);
	}
	
	@UseGuards(SessionGuard)
	@Post("api/sessions/delete")
	async deleteDeviceSession(
		@CurrentUserId() userId: number,
		@Body("sessionId") sessionId?: number
	) {
		return this.userService.deleteSession(userId, sessionId, false);
	}
	
	@UseGuards(SessionGuard)
	@Post("api/sessions/deleteCurrent")
	async deleteCurrentSession(
		@CurrentUserId() userId: number,
		@CurrentToken() token: string
	) {
		return this.userService.deleteCurrentSession(userId, token);
	}
}
