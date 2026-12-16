import { describe, it, expect, beforeEach, vi } from "vitest";
import { ExecutionContext, HttpException, HttpStatus, UnauthorizedException } from "@nestjs/common";
import { Reflector } from "@nestjs/core";
import { SessionGuard } from "../../src/auth/session.guard";
import { SessionInfo, SessionService, SessionStatus } from "../../src/services/session.service";
import { NO_TEAM_PERMISSIONS, type TeamPermissions } from "../../src/database/tables/TeamPermission";

function sessionInfo(status: SessionStatus, teamId: number | null = null, permissions: TeamPermissions | null = null): SessionInfo {
	return { status, teamId, permissions, purchaseIdVersion: 0 };
}

describe("SessionGuard", () => {
	let guard: SessionGuard;
	let sessionServiceMock: Partial<SessionService>;
	let requirePayment: boolean | undefined;

	beforeEach(() => {
		sessionServiceMock = {
			// Like SessionService, sessions without userId or token are invalid
			checkSession: vi.fn(async (userId?: number, token?: string) => sessionInfo(userId && token ? SessionStatus.Valid : SessionStatus.Invalid)),
		};
		requirePayment = undefined;
		const reflector = { get: () => requirePayment } as unknown as Reflector;
		guard = new SessionGuard(sessionServiceMock as SessionService, reflector);
	});

	function createMockContext(body: any): ExecutionContext {
		const request = { body, user: undefined };
		return {
			switchToHttp: () => ({
				getRequest: () => request,
			}),
			getHandler: () => undefined,
		} as unknown as ExecutionContext;
	}

	it("should throw UnauthorizedException when userId is missing", async () => {
		const context = createMockContext({ token: "token123" });
		await expect(guard.canActivate(context)).rejects.toThrow(UnauthorizedException);
	});

	it("should throw UnauthorizedException when token is missing", async () => {
		const context = createMockContext({ userId: 12345 });
		await expect(guard.canActivate(context)).rejects.toThrow(UnauthorizedException);
	});

	it("should throw UnauthorizedException when body is missing", async () => {
		const context = createMockContext(undefined);
		await expect(guard.canActivate(context)).rejects.toThrow(UnauthorizedException);
	});

	it("should throw UnauthorizedException when the session is invalid", async () => {
		(sessionServiceMock.checkSession as any).mockResolvedValue(sessionInfo(SessionStatus.Invalid));
		const context = createMockContext({ userId: 12345, token: "token123", clientVersion: "1.2.3+4" });
		await expect(guard.canActivate(context)).rejects.toThrow(UnauthorizedException);
		expect(sessionServiceMock.checkSession).toHaveBeenCalledWith(12345, "token123", false, "1.2.3+4");
	});

	it("should allow sessions with expired payment for endpoints that do not require payment", async () => {
		(sessionServiceMock.checkSession as any).mockResolvedValue(sessionInfo(SessionStatus.PaymentExpired));
		const context = createMockContext({ userId: 12345, token: "token123" });
		await expect(guard.canActivate(context)).resolves.toBe(true);
		expect(context.switchToHttp().getRequest().user).toEqual({ userId: 12345, token: "token123", status: SessionStatus.PaymentExpired, teamId: null, permissions: null, purchaseIdVersion: 0 });
	});

	it("should throw Payment Required with errorPaymentExpired when the payment expired", async () => {
		requirePayment = true;
		(sessionServiceMock.checkSession as any).mockResolvedValue(sessionInfo(SessionStatus.PaymentExpired));
		const context = createMockContext({ userId: 12345, token: "token123" });
		const error = await guard.canActivate(context).catch((e) => e);
		expect(error).toBeInstanceOf(HttpException);
		expect(error.getStatus()).toBe(HttpStatus.PAYMENT_REQUIRED);
		expect(error.getResponse()).toEqual({ success: false, message: "errorPaymentExpired", data: { teamId: null, permissions: null } });
	});

	it("should attach user to request and return true when checkSession succeeds", async () => {
		(sessionServiceMock.checkSession as any).mockResolvedValue(sessionInfo(SessionStatus.Valid));
		const body = { userId: 12345, token: "token123" };
		const context = createMockContext(body);
		const result = await guard.canActivate(context);

		expect(result).toBe(true);
		expect(context.switchToHttp().getRequest().user).toEqual({
			userId: 12345,
			token: "token123",
			status: SessionStatus.Valid,
			teamId: null,
			permissions: null,
			purchaseIdVersion: 0,
		});
	});

	it("should attach the team and permissions of the user to the request", async () => {
		const permissions = { ...NO_TEAM_PERMISSIONS, isAdmin: true };
		(sessionServiceMock.checkSession as any).mockResolvedValue(sessionInfo(SessionStatus.Valid, 777, permissions));
		const context = createMockContext({ userId: 12345, token: "token123" });
		await expect(guard.canActivate(context)).resolves.toBe(true);
		expect(context.switchToHttp().getRequest().user).toMatchObject({ userId: 12345, teamId: 777, permissions });
	});
});
