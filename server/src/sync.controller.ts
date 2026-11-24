import { Body, Controller, Inject, Post, UseGuards } from "@nestjs/common";
import { SyncDeletions, SyncService, SyncUpdates } from "./sync.service";
import { ServerResponse } from "./ServerResponse";
import { Payment, SessionGuard } from "./auth/session.guard";
import { CurrentToken, CurrentUserId } from "./auth/user.decorator";

@Controller()
export class SyncController {
	@Inject(SyncService)
	private readonly syncService: SyncService;

	constructor(syncService: SyncService) {
		this.syncService = syncService;
	}
	
	@UseGuards(SessionGuard)
	@Payment(true)
	@Post("api/sync")
	async sync(
		@CurrentUserId() userId: number,
		@CurrentToken() token: string,
		@Body("lastSync") lastSync?: number,
		@Body("updates") updates?: SyncUpdates,
		@Body("deletions") deletions?: SyncDeletions
	): Promise<ServerResponse> {
		return this.syncService.sync(userId, token, lastSync, updates, deletions);
	}
}
