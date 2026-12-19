import { CanActivate, createParamDecorator, ExecutionContext, HttpException, HttpStatus, Inject, Injectable } from "@nestjs/common";
import { ShareRow, ShareService } from "../services/share.service";
import { ServerResponse } from "../ServerResponse";

/**
 * Lets requests through that contain the token of an existing share link that is not expired (see ShareService).
 * The share can be read with {@link CurrentShare}.
 */
@Injectable()
export class ShareGuard implements CanActivate {
	@Inject(ShareService)
	private readonly shareService: ShareService;

	constructor(shareService: ShareService) {
		this.shareService = shareService;
	}

	async canActivate(context: ExecutionContext): Promise<boolean> {
		const request = context.switchToHttp().getRequest();
		const token: unknown = request.body?.token;
		const share = typeof token === "string" && token ? await this.shareService.findShare(token) : undefined;
		if(!share) {
			const response: ServerResponse = { success: false, message: "shareNotFound" };
			throw new HttpException(response, HttpStatus.NOT_FOUND);
		}
		if(share.expires !== null && share.expires <= Date.now()) {
			const response: ServerResponse = { success: false, message: "shareExpired" };
			throw new HttpException(response, HttpStatus.GONE);
		}
		request.share = share;
		return true;
	}
}

/** The share of the request (set by {@link ShareGuard}) */
export const CurrentShare = createParamDecorator(
	(data: unknown, ctx: ExecutionContext): ShareRow | undefined => {
		return ctx.switchToHttp().getRequest().share;
	}
);
