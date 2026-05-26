import { Body, Controller, Post, Inject } from "@nestjs/common";
import { UserService } from "./user.service";

@Controller()
export class LoginController {
	@Inject(UserService)
	private readonly userService: UserService;
	
	constructor(userService: UserService) {
		this.userService = userService;
	}
	
	@Post("login")
	async login(@Body() body: { username?: string; password?: string }) {
		return this.userService.login(body.username, body.password);
	}
	
	@Post("register")
	async register(@Body() body: { username?: string; password?: string }) {
		return this.userService.register(body.username, body.password);
	}
}
