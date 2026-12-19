import { Body, Controller, Inject, Post, UseGuards } from "@nestjs/common";
import { ShareRow, ShareService } from "../services/share.service";
import { CurrentShare, ShareGuard } from "../auth/share.guard";
import { ServerResponse } from "../ServerResponse";
import { SessionGuard } from "../auth/session.guard";
import { CurrentScope } from "../auth/user.decorator";
import { UserScope } from "../auth/scope";
import { IpLimit } from "../auth/ip-throttler.guard";

/**
 * Share links of projects and tasks (see ShareService). Managing them needs a session of the owner,
 * loading and changing the tasks of a link only needs its token (see ShareGuard). The payment status is not checked.
 */
@Controller("api/share")
export class ShareController {
	@Inject(ShareService)
	private readonly shareService: ShareService;

	constructor(shareService: ShareService) {
		this.shareService = shareService;
	}

	@UseGuards(SessionGuard)
	@Post("list")
	async list(
		@CurrentScope() scope: UserScope,
		@Body("shareType") shareType?: unknown,
		@Body("entryIdHash") entryIdHash?: unknown,
	): Promise<ServerResponse> {
		return this.shareService.list(scope, shareType, entryIdHash);
	}

	@UseGuards(SessionGuard)
	@Post("create")
	async create(@CurrentScope() scope: UserScope, @Body() body: Record<string, unknown>): Promise<ServerResponse> {
		return this.shareService.create(scope, body);
	}

	@UseGuards(SessionGuard)
	@Post("update")
	async update(@CurrentScope() scope: UserScope, @Body() body: Record<string, unknown>): Promise<ServerResponse> {
		return this.shareService.update(scope, body.shareId, body);
	}

	@UseGuards(SessionGuard)
	@Post("delete")
	async delete(@CurrentScope() scope: UserScope, @Body("shareId") shareId?: unknown): Promise<ServerResponse> {
		return this.shareService.delete(scope, shareId);
	}

	// Guards of lower decorators run first: the IP limit also counts requests with invalid tokens
	@UseGuards(ShareGuard)
	@IpLimit(60, 60 * 1000)
	@Post("load")
	async load(@CurrentShare() share: ShareRow): Promise<ServerResponse> {
		return this.shareService.load(share);
	}

	@UseGuards(ShareGuard)
	@IpLimit(120, 60 * 1000)
	@Post("change")
	async change(
		@CurrentShare() share: ShareRow,
		@Body("updates") updates?: unknown,
		@Body("deletions") deletions?: unknown,
	): Promise<ServerResponse> {
		return this.shareService.change(share, updates, deletions);
	}
}
