import { applyDecorators, ExecutionContext, HttpException, HttpStatus, Injectable, UseGuards } from "@nestjs/common";
import { Throttle, ThrottlerGuard } from "@nestjs/throttler";
import { ServerResponse } from "../ServerResponse";

/** Name of the throttler (see ThrottlerModule in AppModule) that limits requests per IP */
export const IP_THROTTLER = "ip";

/**
 * Limits requests per IP (see {@link IpLimit}). Behind a reverse proxy, the IP is only correct if TRUST_PROXY is set
 * (see main.ts), otherwise all requests count for the IP of the proxy.
 * Responds with HTTP 429 and the message "tooManyRequests", which the client translates.
 */
@Injectable()
export class IpThrottlerGuard extends ThrottlerGuard {
	protected override async throwThrottlingException(_context: ExecutionContext): Promise<void> {
		const response: ServerResponse = { success: false, message: "tooManyRequests" };
		throw new HttpException(response, HttpStatus.TOO_MANY_REQUESTS);
	}
}

/**
 * Allows [limit] requests per IP to this route within [ttlMs]. Every route counts on its own.
 * When the limit is reached, further requests are rejected for the rest of [ttlMs].
 */
export function IpLimit(limit: number, ttlMs: number) {
	return applyDecorators(
		UseGuards(IpThrottlerGuard),
		Throttle({ [IP_THROTTLER]: { limit, ttl: ttlMs, blockDuration: ttlMs } }),
	);
}
