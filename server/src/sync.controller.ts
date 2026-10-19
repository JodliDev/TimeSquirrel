import { Body, Controller, Inject, Post } from "@nestjs/common";
import { SyncRequest, SyncService } from "./sync.service";
import { ServerResponse } from "./ServerResponse";

@Controller()
export class SyncController {
	@Inject(SyncService)
	private readonly syncService: SyncService;

	constructor(syncService: SyncService) {
		this.syncService = syncService;
	}

	@Post("api/sync")
	async sync(@Body() body: SyncRequest): Promise<ServerResponse> {
		return this.syncService.sync(body);
	}
}
