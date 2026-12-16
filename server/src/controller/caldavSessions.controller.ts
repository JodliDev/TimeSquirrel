import { Body, Controller, Inject, Post, UseGuards } from '@nestjs/common';
import { SessionGuard } from "../auth/session.guard";
import { CurrentUserId } from "../auth/user.decorator";
import { SessionService } from "../services/session.service";

@Controller("api/caldavSession")
export class CalDavSessionController {
	@Inject(SessionService)
	private readonly sessionService: SessionService;
	
	
	constructor(sessionService: SessionService) {
		this.sessionService = sessionService;
	}
	
	// Not below /caldav, which is handled by CalDavServer
	@UseGuards(SessionGuard)
	@Post("list")
	async listCalDavSessions(@CurrentUserId() userId: number) {
		return this.sessionService.listCalDavSessions(userId);
	}
	
	@UseGuards(SessionGuard)
	@Post("create")
	async createCalDavSession(
		@CurrentUserId() userId: number,
		@Body("description") description?: string
	) {
		return this.sessionService.createCalDavSession(userId, description);
	}
	
	@UseGuards(SessionGuard)
	@Post("delete")
	async deleteCalDavSession(
		@CurrentUserId() userId: number,
		@Body("sessionId") sessionId?: number
	) {
		return this.sessionService.deleteSession(userId, sessionId, true);
	}
}
