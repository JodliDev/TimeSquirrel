import { Body, Controller, Inject, Post, UseGuards } from "@nestjs/common";
import { SyncDeletions, SyncService, SyncUpdates } from "../services/sync.service";
import { ServerResponse } from "../ServerResponse";
import { Payment, SessionGuard } from "../auth/session.guard";
import { CurrentPurchaseIdVersion, CurrentScope, CurrentToken } from "../auth/user.decorator";
import { UserScope } from "../auth/scope";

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
		@CurrentScope() scope: UserScope,
		@CurrentToken() token: string,
		@Body("cursor") cursor?: number,
		@Body("updates") updates?: SyncUpdates,
		@Body("deletions") deletions?: SyncDeletions,
		@CurrentPurchaseIdVersion() purchaseIdVersion?: number,
	): Promise<ServerResponse> {
		return this.syncService.sync(scope, token, cursor, updates, deletions, purchaseIdVersion);
	}
}
