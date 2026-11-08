import { Body, Controller, Post, Inject } from "@nestjs/common";
import { UserService } from "./user.service";

@Controller()
export class UserController {
	@Inject(UserService)
	private readonly userService: UserService;
	
	constructor(userService: UserService) {
		this.userService = userService;
	}
	
	@Post("login")
	async login(@Body() body: { username?: string; password?: string; description?: string }) {
		return this.userService.login(body.username, body.password, body.description);
	}
	
	@Post("register")
	async register(@Body() body: { username?: string; password?: string }) {
		return this.userService.register(body.username, body.password);
	}
	
	@Post("confirmSession")
	async confirmSession(@Body() body: { userId?: number; token?: string }) {
		return this.userService.confirmSession(body.userId, body.token);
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
		return this.userService.deleteCalDavSession(body.userId, body.token, body.sessionId);
	}
}
