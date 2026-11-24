import { createParamDecorator, ExecutionContext } from "@nestjs/common";

export interface UserSession {
	userId: number;
	token: string;
}

export const CurrentUser = createParamDecorator(
	(data: unknown, ctx: ExecutionContext): UserSession | undefined => {
		const request = ctx.switchToHttp().getRequest();
		return request.user;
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
