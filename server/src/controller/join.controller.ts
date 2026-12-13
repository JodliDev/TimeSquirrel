import { Body, Controller, Inject, Post, UseGuards } from "@nestjs/common";
import { JoinService } from "../services/join.service";
import { ServerResponse } from "../ServerResponse";
import { SessionGuard } from "../auth/session.guard";
import { CurrentUserId } from "../auth/user.decorator";
import { IpLimit } from "../auth/ip-throttler.guard";

@Controller("api/join")
export class JoinController {
	@Inject(JoinService)
	private readonly joinService: JoinService;
	
	constructor(joinService: JoinService) {
		this.joinService = joinService;
	}
	
	@IpLimit(20, 10 * 60 * 1000)
	@Post("request")
	async request(@Body() body: { newDescription?: string }): Promise<ServerResponse> {
		return this.joinService.request(body.newDescription);
	}
	
	// Sends emails, and tells whether an email address is used by an account
	@IpLimit(10, 60 * 60 * 1000)
	@Post("requestEmail")
	async requestEmail(@Body() body: { email?: string; newDescription?: string }): Promise<ServerResponse> {
		return this.joinService.requestEmail(body.email, body.newDescription);
	}
	
	@IpLimit(20, 10 * 60 * 1000)
	@Post("approveEmail")
	async approveEmail(@Body() body: { joinSecret?: string; joinCode?: string }): Promise<ServerResponse> {
		return this.joinService.approveEmail(body.joinSecret, body.joinCode);
	}
	
	// Polled by the new device while it waits for the approval
	@IpLimit(120, 60 * 1000)
	@Post("status")
	async status(@Body() body: { joinSecret?: string }): Promise<ServerResponse> {
		return this.joinService.status(body.joinSecret);
	}
	
	@IpLimit(20, 10 * 60 * 1000)
	@Post("accept")
	async accept(@Body() body: { joinSecret?: string }): Promise<ServerResponse> {
		return this.joinService.accept(body.joinSecret);
	}
	
	@IpLimit(20, 10 * 60 * 1000)
	@Post("reject")
	async reject(@Body() body: { joinSecret?: string }): Promise<ServerResponse> {
		return this.joinService.reject(body.joinSecret);
	}
	
	@UseGuards(SessionGuard)
	@Post("search")
	async search(
		@CurrentUserId() userId: number,
		@Body("joinCode") joinCode?: string
	): Promise<ServerResponse> {
		return this.joinService.search(userId, joinCode);
	}
	
	@UseGuards(SessionGuard)
	@Post("approve")
	async approve(
		@CurrentUserId() userId: number,
		@Body("joinCode") joinCode?: string,
		@Body("existingDescription") existingDescription?: string
	): Promise<ServerResponse> {
		return this.joinService.approve(userId, joinCode, existingDescription);
	}
}
