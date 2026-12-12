import { Body, Controller, Post, Inject, UseGuards } from "@nestjs/common";
import { UserService } from "../services/user.service";
import { SessionGuard } from "../auth/session.guard";
import { CurrentToken, CurrentUserId } from "../auth/user.decorator";

@Controller()
export class UserController {
	@Inject(UserService)
	private readonly userService: UserService;
	
	constructor(userService: UserService) {
		this.userService = userService;
	}
	
	@Post("api/createUser")
	async createUser(@Body() body: { description?: string }) {
		return this.userService.createUser(body.description);
	}
	
	@Post("confirmSession")
	async confirmSession(@Body() body: { userId?: number; token?: string }) {
		return this.userService.confirmSession(body.userId, body.token);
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
