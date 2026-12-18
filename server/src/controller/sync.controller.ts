import { Body, Controller, Inject, Post, Res, UseGuards } from "@nestjs/common";
import type { Response } from "express";
import { SyncDeletions, SyncService, SyncUpdates } from "../services/sync.service";
import { ServerResponse } from "../ServerResponse";
import { Payment, SessionGuard } from "../auth/session.guard";
import { CurrentPurchaseIdVersion, CurrentScope, CurrentToken, CurrentUser, UserSession } from "../auth/user.decorator";
import { UserScope } from "../auth/scope";
import { SyncNotifier } from "../services/sync-notifier.service";
import { SessionService, SessionStatus } from "../services/session.service";

@Controller()
export class SyncController {
	@Inject(SyncService)
	private readonly syncService: SyncService;
	
	@Inject(SyncNotifier)
	private readonly syncNotifier: SyncNotifier;
	
	@Inject(SessionService)
	private readonly sessionService: SessionService;

	constructor(syncService: SyncService, syncNotifier: SyncNotifier, sessionService: SessionService) {
		this.syncService = syncService;
		this.syncNotifier = syncNotifier;
		this.sessionService = sessionService;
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
	
	/**
	 * A server-sent event stream that sends a `sync` event (see {@link SyncEvent}) whenever the client should sync.
	 * A POST request, so the credentials are sent in the body like for all other requests (EventSource can not do that).
	 */
	@UseGuards(SessionGuard)
	@Payment(true)
	@Post("api/sync/events")
	events(@CurrentUser() user: UserSession, @Res() res: Response): void {
		const { userId, token } = user;
		this.syncNotifier.listen(userId, user.teamId, res, async () => {
			const session = await this.sessionService.checkSession(userId, token);
			return session.status === SessionStatus.Valid ? { teamId: session.teamId } : null;
		});
	}
}
