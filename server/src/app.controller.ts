import { Controller, Get, Inject } from "@nestjs/common";
import { AppService } from "./app.service";

@Controller()
export class AppController {
	@Inject(AppService)
	private readonly appService: AppService;
	
	constructor(appService: AppService) {
		this.appService = appService;
	}

	@Get()
	getHello(): string {
		return this.appService.getHello();
	}
}
