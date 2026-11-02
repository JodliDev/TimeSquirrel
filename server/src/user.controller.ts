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
	
	@Post("createCalDavLogin")
	async createCalDavLogin(@Body() body: { userId?: number; token?: string; description?: string }) {
		return this.userService.createCalDavLogin(body.userId, body.token, body.description);
	}
	
	@Post("getCalDavLogins")
	async getCalDavLogins(@Body() body: { userId?: number; token?: string }) {
		return this.userService.getCalDavLogins(body.userId, body.token);
	}
	
	@Post("deleteCalDavLogin")
	async deleteCalDavLogin(@Body() body: { userId?: number; token?: string; id?: number }) {
		return this.userService.deleteCalDavLogin(body.userId, body.token, body.id);
	}
	}
