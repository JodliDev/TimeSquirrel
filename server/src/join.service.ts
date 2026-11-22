import { Inject, Injectable } from "@nestjs/common";
import { Cron, CronExpression } from "@nestjs/schedule";
import { Kysely } from "kysely";
import { createHash, randomBytes, randomInt } from "crypto";
import { KyselyDatabase } from "./database/definitions";
import { ServerResponse } from "./ServerResponse";
import { UserService } from "./user.service";

/** How long a join request can be used */
export const JOIN_REQUEST_LIFETIME_MS = 5 * 60 * 1000;
const JOIN_CODE_MIN = 10000;
const JOIN_CODE_MAX = 99999;

function hashSecret(joinSecret: string): string {
	return createHash("sha256").update(joinSecret).digest("hex");
}

/**
 * Lets a new device join the user of an existing device:
 * 1. The new device creates a request ({@link request}), shows its join code and polls {@link status}.
 * 2. The existing device claims the request via the join code ({@link search}) and approves it ({@link approve}).
 * 3. The new device accepts ({@link accept}) or rejects ({@link reject}) the approved request.
 *
 * The join secret never leaves the new device, so only the new device can receive the session of the user.
 */
@Injectable()
export class JoinService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;
	
	@Inject(UserService)
	private readonly userService: UserService;
	
	constructor(db: Kysely<KyselyDatabase>, userService: UserService) {
		this.db = db;
		this.userService = userService;
	}
	
	private selectValidRequests() {
		return this.db
			.selectFrom("JoinRequests")
			.selectAll()
			.where("codeDate", ">", Date.now() - JOIN_REQUEST_LIFETIME_MS);
	}
	
	private findBySecret(joinSecret?: string) {
		return joinSecret
			? this.selectValidRequests().where("joinSecretHash", "=", hashSecret(joinSecret)).executeTakeFirst()
			: Promise.resolve(undefined);
	}
	
	/** Creates a join request with a join code that is unique among all valid join requests. */
	async request(newDescription?: string): Promise<ServerResponse> {
		let joinCode: number;
		do {
			joinCode = randomInt(JOIN_CODE_MIN, JOIN_CODE_MAX + 1);
		} while(await this.selectValidRequests().where("joinCode", "=", joinCode).executeTakeFirst());
		
		const joinSecret = randomBytes(32).toString("hex");
		await this.db
			.insertInto("JoinRequests")
			.values({
				joinCode,
				codeDate: Date.now(),
				joinSecretHash: hashSecret(joinSecret),
				newDescription: newDescription || "UNKNOWN DEVICE",
				claimedUserId: null,
				existingDescription: null,
			})
			.execute();
		return { success: true, data: { joinSecret, joinCode } };
	}
	
	/** Returns whether the request was approved yet and the description of the approving device. */
	async status(joinSecret?: string): Promise<ServerResponse> {
		const request = await this.findBySecret(joinSecret);
		if(!request) {
			return { success: false, message: "joinCodeExpired" };
		}
		return {
			success: true,
			data: request.approved
				? { approved: true, existingDescription: request.existingDescription }
				: { approved: false },
		};
	}
	
	/** Creates a session for the user that approved the request (called by the new device). The request is removed. */
	async accept(joinSecret?: string): Promise<ServerResponse> {
		const request = await this.findBySecret(joinSecret);
		if(!request) {
			return { success: false, message: "joinCodeExpired" };
		}
		if(!request.approved || request.claimedUserId === null) {
			return { success: false, message: "joinRequestNotApproved" };
		}
		
		await this.db
			.deleteFrom("JoinRequests")
			.where("joinRequestId", "=", request.joinRequestId)
			.execute();
		const userId = request.claimedUserId;
		const { token } = await this.userService.createSession(userId, request.newDescription, false);
		return { success: true, data: { userId, token } };
	}
	
	/** Removes the request without creating a session (called by the new device). */
	async reject(joinSecret?: string): Promise<ServerResponse> {
		if(joinSecret) {
			await this.db
				.deleteFrom("JoinRequests")
				.where("joinSecretHash", "=", hashSecret(joinSecret))
				.execute();
		}
		return { success: true };
	}
	
	/**
	 * Claims the request of [joinCode] for the user of the given session and returns the description of the new device.
	 * A request can only be claimed once, so a request that was claimed by someone else is reported as invalid.
	 */
	async search(userId?: number, token?: string, joinCode?: number): Promise<ServerResponse> {
		if(!(await this.userService.checkSession(userId, token))) {
			return { success: false, message: "errorNoPermission" };
		}
		const request = joinCode
			? await this.selectValidRequests()
				.where("joinCode", "=", joinCode)
				.where("claimedUserId", "is", null)
				.executeTakeFirst()
			: undefined;
		if(!request) {
			return { success: false, message: "joinCodeInvalid" };
		}
		
		const result = await this.db
			.updateTable("JoinRequests")
			.set({ claimedUserId: userId! })
			.where("joinRequestId", "=", request.joinRequestId)
			// Prevents claiming a request that was claimed by a parallel request in the meantime
			.where("claimedUserId", "is", null)
			.executeTakeFirst();
		if(Number(result.numUpdatedRows) === 0) {
			return { success: false, message: "joinCodeInvalid" };
		}
		return { success: true, data: { newDescription: request.newDescription || "UNKNOWN DEVICE" } };
	}
	
	/** Approves the request of [joinCode], which has to be claimed by the user of the given session before. */
	async approve(userId?: number, token?: string, joinCode?: number, existingDescription?: string): Promise<ServerResponse> {
		if(!(await this.userService.checkSession(userId, token))) {
			return { success: false, message: "errorNoPermission" };
		}
		const result = joinCode
			? await this.db
				.updateTable("JoinRequests")
				.set({ approved: true, existingDescription: existingDescription || "UNKNOWN DEVICE" })
				.where("joinCode", "=", joinCode)
				.where("claimedUserId", "=", userId!)
				.where("approved", "=", false)
				.where("codeDate", ">", Date.now() - JOIN_REQUEST_LIFETIME_MS)
				.executeTakeFirst()
			: undefined;
		if(!result || Number(result.numUpdatedRows) === 0) {
			return { success: false, message: "joinCodeInvalid" };
		}
		return { success: true };
	}
	
	/** Removes all join requests that can not be used anymore. */
	@Cron(CronExpression.EVERY_DAY_AT_MIDNIGHT)
	async deleteExpiredJoinRequests(): Promise<void> {
		await this.db
			.deleteFrom("JoinRequests")
			.where("codeDate", "<", Date.now() - JOIN_REQUEST_LIFETIME_MS)
			.execute();
	}
}
