import { Inject, Injectable } from "@nestjs/common";
import { getStorageToken, ThrottlerStorage } from "@nestjs/throttler";

/**
 * Limits actions per key (e.g. per user) instead of per IP, since the server might run behind a reverse proxy.
 * Counters are kept in memory (storage of @nestjs/throttler), so they are reset when the server restarts.
 */
@Injectable()
export class RateLimitService {
	@Inject(getStorageToken())
	private readonly storage: ThrottlerStorage;
	
	constructor(storage: ThrottlerStorage) {
		this.storage = storage;
	}
	
	/**
	 * Counts one [action] of [key]. Returns false if [key] did [action] more than [limit] times within [ttlMs]
	 * (in which case the action is blocked for [ttlMs]).
	 */
	async consume(action: string, key: string | number, limit: number, ttlMs: number): Promise<boolean> {
		const record = await this.storage.increment(`${action}:${key}`, ttlMs, limit, ttlMs, action);
		return !record.isBlocked;
	}
}
