import { Inject, Injectable, Logger } from "@nestjs/common";
import { Cron, CronExpression } from "@nestjs/schedule";
import { Kysely } from "kysely";
import { randomBytes, randomInt } from "crypto";
import { hashSecret } from "../hash";
import { KyselyDatabase } from "../database/definitions";
import { RateLimitService } from "./rate-limit.service";
import { ServerResponse } from "../ServerResponse";
import { isValidEmail, normalizeEmail, UserResponse } from "./user.service";
import { SessionService } from "./session.service";
import { MailService } from "./mail.service";
import { JoinRequest } from "../database/tables/JoinRequest";
import { Insertable, Selectable } from "kysely";

/** How long a join request of a new device can be used */
export const JOIN_REQUEST_LIFETIME_MS = 5 * 60 * 1000;
/** How long a request to join a team can be used (see TeamService) */
export const TEAM_JOIN_REQUEST_LIFETIME_MS = 7 * 24 * 60 * 60 * 1000;
/** Characters of a join code. Similar looking characters (0/O, 1/I/L) are left out */
export const JOIN_CODE_CHARACTERS = "23456789ABCDEFGHJKMNPQRSTUVWXYZ";
export const JOIN_CODE_LENGTH = 6;

export const MAX_FAILED_EMAIL_ATTEMPTS = 5;
/** How often a new join code is generated if it is already used by another valid request */
const MAX_JOIN_CODE_GENERATION_ATTEMPTS = 10;
export const RATE_LIMIT_WINDOW_MS = 60 * 60 * 1000;
/** How often a user can search for join codes within {@link RATE_LIMIT_WINDOW_MS} */
export const MAX_SEARCHES_PER_WINDOW = 10;
/** How many join codes can be sent to the email address of a user within {@link RATE_LIMIT_WINDOW_MS} */
export const MAX_EMAIL_REQUESTS_PER_WINDOW = 3;
/** Number of wrong join codes after which an email request is deleted */

function generateJoinCode(): string {
	let joinCode = "";
	for(let i = 0; i < JOIN_CODE_LENGTH; ++i) {
		joinCode += JOIN_CODE_CHARACTERS[randomInt(JOIN_CODE_CHARACTERS.length)];
	}
	return joinCode;
}

/** Join codes can be entered in lower case and with spaces or dashes */
export function normalizeJoinCode(joinCode?: unknown): string {
	return typeof joinCode === "string" ? joinCode.toUpperCase().replace(/[\s-]/g, "") : "";
}

/** Oldest codeDate of a join request that can still be used */
export function minCodeDate(isTeam: boolean, now: number = Date.now()): number {
	return now - (isTeam ? TEAM_JOIN_REQUEST_LIFETIME_MS : JOIN_REQUEST_LIFETIME_MS);
}

/**
 * Lets a new device join the user of an existing device:
 * 1. The new device creates a request ({@link request}), shows its join code and polls {@link status}.
 * 2. The existing device claims the request via the join code ({@link search}) and approves it ({@link approve}).
 * 3. The new device accepts ({@link accept}) or rejects ({@link reject}) the approved request.
 *
 * Alternatively, the new device can join via the email address of the user:
 * 1. The new device creates a request ({@link requestEmail}), the join code is sent to the email address.
 * 2. The new device sends the join code from the email together with its join secret ({@link approveEmail}).
 *
 * The join secret never leaves the new device, so only the new device can receive the session of the user.
 *
 * Team join requests (see TeamService) are stored in the same table (with {@link JoinRequest.isTeam}) and are ignored here.
 */
@Injectable()
export class JoinService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;
	
	@Inject(SessionService)
	private readonly sessionService: SessionService;
	
	@Inject(MailService)
	private readonly mailService: MailService;
	
	@Inject(RateLimitService)
	private readonly rateLimit: RateLimitService;
	
	private readonly logger = new Logger(JoinService.name);
	
	constructor(db: Kysely<KyselyDatabase>, sessionService: SessionService, mailService: MailService, rateLimit: RateLimitService) {
		this.db = db;
		this.sessionService = sessionService;
		this.mailService = mailService;
		this.rateLimit = rateLimit;
	}
	
	/** Join requests of devices or (if [isTeam]) of team members that did not expire yet */
	selectValidRequests(isTeam: boolean) {
		return this.db
			.selectFrom("JoinRequests")
			.selectAll()
			.where("isTeam", "=", isTeam)
			.where("codeDate", ">", minCodeDate(isTeam));
	}
	
	private findBySecret(joinSecret?: string) {
		return joinSecret
			? this.selectValidRequests(false).where("joinSecretHash", "=", hashSecret(joinSecret)).executeTakeFirst()
			: Promise.resolve(undefined);
	}
	
	/** Whether [joinCode] is used by a valid device or team join request */
	private async isJoinCodeUsed(joinCode: string): Promise<boolean> {
		const now = Date.now();
		const request = await this.db
			.selectFrom("JoinRequests")
			.select("joinRequestId")
			.where("joinCode", "=", joinCode)
			.where((eb) => eb.or([
				eb.and([eb("isTeam", "=", false), eb("codeDate", ">", minCodeDate(false, now))]),
				eb.and([eb("isTeam", "=", true), eb("codeDate", ">", minCodeDate(true, now))]),
			]))
			.executeTakeFirst();
		return !!request;
	}
	
	/** Creates a join request with a join code that is unique among all valid join requests. */
	async request(newDescription?: string): Promise<ServerResponse> {
		const request = await this.createRequest({ newDescription: newDescription || "UNKNOWN DEVICE" });
		if(!request) {
			return { success: false, message: "tooManyRequests" };
		}
		return { success: true, data: { joinSecret: request.joinSecret, joinCode: request.joinCode } };
	}
	
	/**
	 * Creates a join request for the user with [email] and sends the join code to that address.
	 * Only the join secret is returned, the join code has to be entered via {@link approveEmail}.
	 */
	async requestEmail(email?: string, newDescription?: string): Promise<ServerResponse> {
		const normalizedEmail = normalizeEmail(email);
		if(!isValidEmail(normalizedEmail)) {
			return { success: false, message: "emailInvalid" };
		}
		const user = await this.db
			.selectFrom("User")
			.select("userId")
			.where("email", "=", normalizedEmail)
			.executeTakeFirst();
		if(!user) {
			return { success: false, message: "emailUnknown" };
		}
		if(!(await this.rateLimit.consume("joinEmail", user.userId, MAX_EMAIL_REQUESTS_PER_WINDOW, RATE_LIMIT_WINDOW_MS))) {
			return { success: false, message: "tooManyRequests" };
		}
		
		const request = await this.createRequest({
			newDescription: newDescription || "UNKNOWN DEVICE",
			claimedUserId: user.userId,
			isEmail: true,
		});
		if(!request) {
			return { success: false, message: "tooManyRequests" };
		}
		const { joinSecret, joinCode, joinRequestId } = request;
		
		try {
			await this.mailService.send(
				normalizedEmail,
				`TimeSquirrel code: ${joinCode}`,
				`Your code to connect "${newDescription || "UNKNOWN DEVICE"}" to your TimeSquirrel sync is: ${joinCode}\n\n`
					+ `The code is valid for ${JOIN_REQUEST_LIFETIME_MS / 60000} minutes. `
					+ "If you did not request it, you can ignore this email.",
			);
		}
		catch(e) {
			this.logger.error(`Could not send join code email: ${e}`);
			await this.db.deleteFrom("JoinRequests").where("joinRequestId", "=", joinRequestId).execute();
			return { success: false, message: "emailSendFailed" };
		}
		return { success: true, data: { joinSecret } };
	}
	
	/**
	 * Creates a session if [joinCode] matches the email request of [joinSecret] (called by the new device).
	 * After {@link MAX_FAILED_EMAIL_ATTEMPTS} wrong codes, the request is removed.
	 */
	async approveEmail(joinSecret?: string, joinCode?: string): Promise<ServerResponse> {
		const request = await this.findBySecret(joinSecret);
		if(!request || !request.isEmail || request.claimedUserId === null) {
			return { success: false, message: "joinCodeExpired" };
		}
		if(request.joinCode !== normalizeJoinCode(joinCode)) {
			// Incremented atomically, so that parallel requests can not exceed the limit
			const updated = await this.db
				.updateTable("JoinRequests")
				.set((eb) => ({ failedAttempts: eb("failedAttempts", "+", 1) }))
				.where("joinRequestId", "=", request.joinRequestId)
				.returning("failedAttempts")
				.executeTakeFirst();
			if(!updated) {
				return { success: false, message: "joinCodeExpired" };
			}
			if(updated.failedAttempts >= MAX_FAILED_EMAIL_ATTEMPTS) {
				await this.deleteRequest(request.joinRequestId);
				return { success: false, message: "tooManyRequests" };
			}
			return { success: false, message: "joinCodeWrong" };
		}
		return this.createSessionAndDelete(request, request.claimedUserId);
	}
	
	/**
	 * Creates a join request with a join code that is unique among all valid (device and team) join requests.
	 * Returns null if no unused join code was found within {@link MAX_JOIN_CODE_GENERATION_ATTEMPTS} attempts.
	 */
	async createRequest(values: Omit<Insertable<JoinRequest>, "joinCode" | "codeDate" | "joinSecretHash" | "requestingUserId" | "teamId"> & Partial<Pick<JoinRequest, "requestingUserId" | "teamId">>) {
		let joinCode: string;
		let attempt = 0;
		do {
			if(++attempt >= MAX_JOIN_CODE_GENERATION_ATTEMPTS) {
				this.logger.error("Could not generate an unused join code");
				return null;
			}
			joinCode = generateJoinCode();
		} while(await this.isJoinCodeUsed(joinCode));
		
		const joinSecret = randomBytes(32).toString("hex");
		const result = await this.db
			.insertInto("JoinRequests")
			.values({
				claimedUserId: null,
				existingDescription: null,
				requestingUserId: null,
				teamId: null,
				...values,
				joinCode,
				codeDate: Date.now(),
				joinSecretHash: hashSecret(joinSecret),
			})
			.executeTakeFirst();
		return { joinSecret, joinCode, joinRequestId: Number(result.insertId) };
	}
	
	async deleteRequest(joinRequestId: number) {
		await this.db
			.deleteFrom("JoinRequests")
			.where("joinRequestId", "=", joinRequestId)
			.execute();
	}
	
	/** Removes [request] and creates a session for [userId] on the new device */
	private async createSessionAndDelete(request: Selectable<JoinRequest>, userId: number): Promise<UserResponse> {
		await this.deleteRequest(request.joinRequestId);
		const { token } = await this.sessionService.createSession(userId, request.newDescription, false);
		const user = await this.db
			.selectFrom("User")
			.select(["paymentExpiresDate", "isDemo", "userLabel"])
			.where("userId", "=", userId)
			.executeTakeFirstOrThrow();
		return {
			success: true,
			data: {
				userId,
				userLabel: user.userLabel,
				demoExpiresDate: user.isDemo ? user.paymentExpiresDate : 0,
				isDemo: user.isDemo,
				token
			}
		};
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
		return this.createSessionAndDelete(request, request.claimedUserId);
	}
	
	/** Removes the request without creating a session (called by the new device). */
	async reject(joinSecret?: string): Promise<ServerResponse> {
		if(joinSecret) {
			await this.db
				.deleteFrom("JoinRequests")
				.where("joinSecretHash", "=", hashSecret(joinSecret))
				.where("isTeam", "=", false)
				.execute();
		}
		return { success: true };
	}
	
	/**
	 * Claims the request of [joinCode] for the user of the given session and returns the description of the new device.
	 * A request can only be claimed once, so a request that was claimed by someone else is reported as invalid.
	 */
	async search(userId: number, joinCode?: string): Promise<ServerResponse> {
		// Counted after the session check, so others can not use up the limit of a user
		if(!(await this.rateLimit.consume("joinSearch", userId, MAX_SEARCHES_PER_WINDOW, RATE_LIMIT_WINDOW_MS))) {
			return { success: false, message: "tooManyRequests" };
		}
		const normalizedJoinCode = normalizeJoinCode(joinCode);
		const request = normalizedJoinCode
			? await this.selectValidRequests(false)
				.where("joinCode", "=", normalizedJoinCode)
				.where("claimedUserId", "is", null)
				.executeTakeFirst()
			: undefined;
		if(!request) {
			return { success: false, message: "joinCodeInvalid" };
		}
		
		const result = await this.db
			.updateTable("JoinRequests")
			.set({ claimedUserId: userId })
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
	async approve(userId: number, joinCode?: string, existingDescription?: string): Promise<ServerResponse> {
		const normalizedJoinCode = normalizeJoinCode(joinCode);
		const result = normalizedJoinCode
			? await this.db
				.updateTable("JoinRequests")
				.set({ approved: true, existingDescription: existingDescription || "UNKNOWN DEVICE" })
				.where("joinCode", "=", normalizedJoinCode)
				.where("claimedUserId", "=", userId)
				.where("approved", "=", false)
				.where("isEmail", "=", false)
				.where("isTeam", "=", false)
				.where("codeDate", ">", minCodeDate(false))
				.executeTakeFirst()
			: undefined;
		if(!result || Number(result.numUpdatedRows) === 0) {
			return { success: false, message: "joinCodeInvalid" };
		}
		return { success: true };
	}
	
	/** Removes all (device and team) join requests that can not be used anymore. */
	@Cron(CronExpression.EVERY_DAY_AT_MIDNIGHT)
	async deleteExpiredJoinRequests(): Promise<void> {
		const now = Date.now();
		await this.db
			.deleteFrom("JoinRequests")
			.where((eb) => eb.or([
				eb.and([eb("isTeam", "=", false), eb("codeDate", "<", minCodeDate(false, now))]),
				eb.and([eb("isTeam", "=", true), eb("codeDate", "<", minCodeDate(true, now))]),
			]))
			.execute();
	}
}
