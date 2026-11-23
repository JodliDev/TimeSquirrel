import { Body, Controller, Inject, Post } from "@nestjs/common";
import { JoinService } from "./join.service";
import { ServerResponse } from "./ServerResponse";

@Controller("api/join")
export class JoinController {
	@Inject(JoinService)
	private readonly joinService: JoinService;
	
	constructor(joinService: JoinService) {
		this.joinService = joinService;
	}
	
	@Post("request")
	async request(@Body() body: { newDescription?: string }): Promise<ServerResponse> {
		return this.joinService.request(body.newDescription);
	}
	
	@Post("requestEmail")
	async requestEmail(@Body() body: { email?: string; newDescription?: string }): Promise<ServerResponse> {
		return this.joinService.requestEmail(body.email, body.newDescription);
	}
	
	@Post("approveEmail")
	async approveEmail(@Body() body: { joinSecret?: string; joinCode?: number }): Promise<ServerResponse> {
		return this.joinService.approveEmail(body.joinSecret, body.joinCode);
	}
	
	@Post("status")
	async status(@Body() body: { joinSecret?: string }): Promise<ServerResponse> {
		return this.joinService.status(body.joinSecret);
	}
	
	@Post("accept")
	async accept(@Body() body: { joinSecret?: string }): Promise<ServerResponse> {
		return this.joinService.accept(body.joinSecret);
	}
	
	@Post("reject")
	async reject(@Body() body: { joinSecret?: string }): Promise<ServerResponse> {
		return this.joinService.reject(body.joinSecret);
	}
	
	@Post("search")
	async search(@Body() body: { userId?: number; token?: string; joinCode?: number }): Promise<ServerResponse> {
		return this.joinService.search(body.userId, body.token, body.joinCode);
	}
	
	@Post("approve")
	async approve(@Body() body: { userId?: number; token?: string; joinCode?: number; existingDescription?: string }): Promise<ServerResponse> {
		return this.joinService.approve(body.userId, body.token, body.joinCode, body.existingDescription);
	}
}
