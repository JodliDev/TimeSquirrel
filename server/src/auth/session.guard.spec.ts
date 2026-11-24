import { describe, it, expect, beforeEach, vi } from "vitest";
import { ExecutionContext, UnauthorizedException } from "@nestjs/common";
import { SessionGuard } from "./session.guard";
import { UserService } from "../user.service";

describe("SessionGuard", () => {
	let guard: SessionGuard;
	let userServiceMock: Partial<UserService>;

	beforeEach(() => {
		userServiceMock = {
			checkSession: vi.fn(),
		};
		guard = new SessionGuard(userServiceMock as UserService);
	});

	function createMockContext(body: any): ExecutionContext {
		const request = { body, user: undefined };
		return {
			switchToHttp: () => ({
				getRequest: () => request,
			}),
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

	it("should throw UnauthorizedException when checkSession returns false", async () => {
		(userServiceMock.checkSession as any).mockResolvedValue(false);
		const context = createMockContext({ userId: 12345, token: "token123" });
		await expect(guard.canActivate(context)).rejects.toThrow(UnauthorizedException);
		expect(userServiceMock.checkSession).toHaveBeenCalledWith(12345, "token123");
	});

	it("should attach user to request and return true when checkSession succeeds", async () => {
		(userServiceMock.checkSession as any).mockResolvedValue(true);
		const body = { userId: 12345, token: "token123" };
		const context = createMockContext(body);
		const result = await guard.canActivate(context);

		expect(result).toBe(true);
		expect(context.switchToHttp().getRequest().user).toEqual({
			userId: 12345,
			token: "token123",
		});
	});
});
