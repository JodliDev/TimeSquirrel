import { Body, Controller, Inject, Post, UseGuards } from '@nestjs/common';
import { SessionGuard } from "../auth/session.guard";
import { CurrentToken, CurrentUserId } from "../auth/user.decorator";
import { SessionService } from "../services/session.service";

@Controller("api/session")
export class SessionController {
	@Inject(SessionService)
	private readonly sessionService: SessionService;
	
	constructor(sessionService: SessionService) {
		this.sessionService = sessionService;
	}
	@UseGuards(SessionGuard)
	@Post("list")
	async listDeviceSessions(
		@CurrentUserId() userId: number,
		@CurrentToken() token: string
	) {
		return this.sessionService.listDeviceSessions(userId, token);
	}
	
	@UseGuards(SessionGuard)
	@Post("delete")
	async deleteDeviceSession(
		@CurrentUserId() userId: number,
		@Body("sessionId") sessionId?: number
	) {
		return this.sessionService.deleteSession(userId, sessionId, false);
	}
	
	@UseGuards(SessionGuard)
	@Post("deleteCurrent")
	async deleteCurrentSession(
		@CurrentUserId() userId: number,
		@CurrentToken() token: string
	) {
		return this.sessionService.deleteCurrentSession(userId, token);
	}
}
