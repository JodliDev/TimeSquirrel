import { Body, Controller, Post, Inject } from "@nestjs/common";
import { UserService } from "./user.service";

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
	
	@Post("api/saveSyncEmail")
	async saveSyncEmail(@Body() body: { userId?: number; token?: string; email?: string }) {
		return this.userService.saveEmail(body.userId, body.token, body.email);
	}
	
	// Not below /caldav, which is handled by CalDavServer
	@Post("api/caldavSessions/list")
	async listCalDavSessions(@Body() body: { userId?: number; token?: string }) {
		return this.userService.listCalDavSessions(body.userId, body.token);
	}
	
	@Post("api/caldavSessions/create")
	async createCalDavSession(@Body() body: { userId?: number; token?: string; description?: string }) {
		return this.userService.createCalDavSession(body.userId, body.token, body.description);
	}
	
	@Post("api/caldavSessions/delete")
	async deleteCalDavSession(@Body() body: { userId?: number; token?: string; sessionId?: number }) {
		return this.userService.deleteSession(body.userId, body.token, body.sessionId, true);
	}
	
	@Post("api/sessions/list")
	async listDeviceSessions(@Body() body: { userId?: number; token?: string }) {
		return this.userService.listDeviceSessions(body.userId, body.token);
	}
	
	@Post("api/sessions/delete")
	async deleteDeviceSession(@Body() body: { userId?: number; token?: string; sessionId?: number }) {
		return this.userService.deleteSession(body.userId, body.token, body.sessionId, false);
	}
	
	@Post("api/sessions/deleteCurrent")
	async deleteCurrentSession(@Body() body: { userId?: number; token?: string }) {
		return this.userService.deleteCurrentSession(body.userId, body.token);
	}
}
