import { Body, Controller, Get, Post, Inject } from '@nestjs/common';
import { AppService } from './app.service';

@Controller()
export class AppController {
	constructor(@Inject(AppService) private readonly appService: AppService) {}

	@Get()
	getHello(): string {
		return this.appService.getHello();
	}

	@Post('login')
	async login(@Body() body: { username?: string; password?: string }) {
		return this.appService.login(body.username, body.password);
	}
}
