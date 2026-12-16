import { createParamDecorator, ExecutionContext } from "@nestjs/common";
import type { UserScope } from "./scope";
import type { SessionStatus } from "../services/session.service";

/** Set by SessionGuard */
export interface UserSession extends UserScope {
	token: string;
	status: SessionStatus;
	/** See Session.purchaseIdVersion */
	purchaseIdVersion: number;
}

export const CurrentUser = createParamDecorator(
	(data: unknown, ctx: ExecutionContext): UserSession | undefined => {
		const request = ctx.switchToHttp().getRequest();
		return request.user;
	}
);

/** The user of the session and its team */
export const CurrentScope = createParamDecorator(
	(data: unknown, ctx: ExecutionContext): UserScope | undefined => {
		const user: UserSession | undefined = ctx.switchToHttp().getRequest().user;
		return user && { userId: user.userId, teamId: user.teamId, permissions: user.permissions };
	}
);

export const CurrentUserId = createParamDecorator(
	(data: unknown, ctx: ExecutionContext): number | undefined => {
		const request = ctx.switchToHttp().getRequest();
		return request.user?.userId;
	}
);

export const CurrentToken = createParamDecorator(
	(data: unknown, ctx: ExecutionContext): string | undefined => {
		const request = ctx.switchToHttp().getRequest();
		return request.user?.token;
	}
);

/** See Session.purchaseIdVersion */
export const CurrentPurchaseIdVersion = createParamDecorator(
	(data: unknown, ctx: ExecutionContext): number | undefined => {
		const request = ctx.switchToHttp().getRequest();
		return request.user?.purchaseIdVersion;
	}
);
