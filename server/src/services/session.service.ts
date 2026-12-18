import { Inject, Injectable } from "@nestjs/common";
import { ServerResponse } from "../ServerResponse";
import { hashSecret } from "../hash";
import type { UserScope } from "../auth/scope";
import { Kysely } from "kysely";
import { KyselyDatabase } from "../database/definitions";
import { PaymentService } from "./payment.service";
import { TEAM_PERMISSION_COLUMNS, toTeamPermissions } from "../database/tables/TeamPermission";
import { randomBytes } from "crypto";
import { SyncNotifier } from "./sync-notifier.service";

export const SessionStatus = {
	Valid: "valid",
	Invalid: "invalid",
	/** The session is valid, but the cloud sync was not paid for */
	PaymentExpired: "paymentExpired",
} as const;
export type SessionStatus = typeof SessionStatus[keyof typeof SessionStatus];

/** Result of {@link SessionService.checkSession} */
export interface SessionInfo extends Pick<UserScope, "teamId" | "permissions"> {
	status: SessionStatus;
	/** See Session.purchaseIdVersion */
	purchaseIdVersion: number;
}

const INVALID_SESSION: SessionInfo = { status: SessionStatus.Invalid, teamId: null, permissions: null, purchaseIdVersion: 0 };


interface CalDavSessionEntry {
	sessionId: number;
	description: string;
	// Used as CalDAV password (the user name is the userId)
	token: string;
	expires: number;
}

/** A device that is connected to the sync of a user */
interface DeviceSessionEntry {
	sessionId: number;
	description: string;
	lastSync: number | undefined | null;
	expires: number;
	isCurrent: boolean;
}

/** Device tokens are only stored as hash. CalDAV tokens are stored as is, so they can be shown to the user again */
export function storedToken(token: string, isCalDav: boolean): string {
	return isCalDav ? token : hashSecret(token);
}

@Injectable()
export class SessionService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;
	
	@Inject(PaymentService)
	private readonly paymentService: PaymentService;
	
	@Inject(SyncNotifier)
	private readonly syncNotifier: SyncNotifier;
	
	constructor(
		db: Kysely<KyselyDatabase>,
		paymentService: PaymentService,
		syncNotifier: SyncNotifier,
	) {
		this.db = db;
		this.paymentService = paymentService;
		this.syncNotifier = syncNotifier;
	}
	
	
	getNewExpiry(): number {
		const expires = new Date();
		expires.setMonth(expires.getMonth() + 6);
		return expires.getTime();
	}
	
	/**
	 * Checks if a valid session exists and loads the team of its user. Expired sessions are deleted.
	 * @param userId id of the user that should be checked. Session will be rejected if undefined
	 * @param token token string of the session. Session will be rejected if undefined
	 * @param isCalDav Whether the session has to be a CalDav session (CalDav sessions cannot be used for anything else).
	 * @param clientVersion Version of the client app that sent the request. Saved in the session if it changed.
	 */
	async checkSession(userId?: number, token?: string, isCalDav: boolean = false, clientVersion?: string): Promise<SessionInfo> {
		if(!userId || !token) {
			return INVALID_SESSION;
		}
		
		const session = await this.db
			.selectFrom("Session")
			.leftJoin("TeamPermissions", "TeamPermissions.userId", "Session.userId")
			.select([
				"Session.sessionId",
				"Session.expires",
				"Session.paymentExpired",
				"Session.hasTeamPayment",
				"Session.clientVersion",
				"Session.purchaseIdVersion",
				"TeamPermissions.teamId",
				...TEAM_PERMISSION_COLUMNS,
			])
			.where("Session.userId", "=", userId)
			.where("Session.token", "=", storedToken(token, isCalDav))
			.where("Session.isCalDav", "=", isCalDav)
			.executeTakeFirst();
		
		const now = Date.now();
		
		if(session && session.expires > now) {
			const teamId = session.teamId ?? null;
			const team = {
				teamId,
				permissions: teamId === null ? null : toTeamPermissions(session),
				purchaseIdVersion: session.purchaseIdVersion,
			};
			if(session.paymentExpired && !session.hasTeamPayment) {
				return { status: SessionStatus.PaymentExpired, ...team };
			}
			if(isCalDav) {
				await this.db
					.updateTable("Session")
					.set({
						lastSync: now,
						expires: this.getNewExpiry(),
						clientVersion: clientVersion ?? "error"
					})
					.where("userId", "=", userId)
					.where("token", "=", storedToken(token!, true))
					.execute();
			}
			return { status: SessionStatus.Valid, ...team };
		}
		else {
			if(session) {
				await this.db.deleteFrom("Session")
					.where("sessionId", "=", session.sessionId)
					.execute();
			}
			return INVALID_SESSION;
		}
	}
	
	async createSession(userId: number, description: string | undefined, isCalDav: boolean): Promise<CalDavSessionEntry> {
		const token = randomBytes(32).toString("hex");
		const expires = this.getNewExpiry();
		const result = await this.db
			.insertInto("Session")
			.values({
				userId,
				token: storedToken(token, isCalDav),
				expires,
				description: description || "",
				isCalDav,
				paymentExpired: await this.paymentService.isPaymentExpired(userId),
				hasTeamPayment: await this.paymentService.hasTeamPayment(userId),
			})
			.executeTakeFirst();
		// The user is active again, so they are warned again before they would be deleted (see deleteExpiredSessions)
		await this.db
			.updateTable("User")
			.set({ warningEmailSent: null })
			.where("userId", "=", userId)
			.where("warningEmailSent", "is not", null)
			.execute();
		
		return {
			sessionId: Number(result.insertId),
			description: description || "",
			token,
			expires,
		};
	}
	
	/**
	 * Returns all CalDAV sessions of [userId].
	 */
	async listCalDavSessions(userId: number): Promise<ServerResponse> {
		const sessions: CalDavSessionEntry[] = await this.db
			.selectFrom("Session")
			.select(["sessionId", "description", "token", "expires"])
			.where("userId", "=", userId)
			.where("isCalDav", "=", true)
			.where("expires", ">", Date.now())
			.orderBy("sessionId")
			.execute();
		return { success: true, data: sessions };
	}
	
	/**
	 * Creates a new CalDAV session for [userId].
	 */
	async createCalDavSession(userId: number, description?: string): Promise<ServerResponse> {
		return { success: true, data: await this.createSession(userId, description, true) };
	}
	
	/**
	 * Returns all device (non CalDAV) sessions of [userId].
	 */
	async listDeviceSessions(userId: number, token: string): Promise<ServerResponse> {
		const currentToken = storedToken(token, false);
		const sessions: DeviceSessionEntry[] = await this.db
			.selectFrom("Session")
			.select((eb) => [
				"sessionId",
				"description",
				"lastSync",
				"expires",
				eb.case().when("token", "=", currentToken).then(true).else(false).end().as("isCurrent")
			])
			.where("userId", "=", userId)
			.where("isCalDav", "=", false)
			.where("expires", ">", Date.now())
			.orderBy("sessionId")
			.execute();
		return { success: true, data: sessions };
	}
	
	/**
	 * Deletes the session [sessionId] of [userId] (a CalDAV session if [isCalDav] is true, otherwise a device session).
	 */
	async deleteSession(userId: number, sessionId: number | undefined, isCalDav: boolean): Promise<ServerResponse> {
		if(!sessionId) {
			return { success: false, message: "sessionIdRequired" };
		}
		await this.db
			.deleteFrom("Session")
			.where("sessionId", "=", sessionId)
			.where("userId", "=", userId)
			.where("isCalDav", "=", isCalDav)
			.execute();
		// Closes the event stream of the deleted session
		await this.syncNotifier.revalidateUser(userId);
		return { success: true };
	}
	
	/** Deletes the (non CalDAV) session of [token], e.g. when a device disconnects from the sync */
	async deleteCurrentSession(userId: number, token: string): Promise<ServerResponse> {
		await this.db
			.deleteFrom("Session")
			.where("userId", "=", userId)
			.where("token", "=", storedToken(token, false))
			.where("isCalDav", "=", false)
			.execute();
		// Closes the event stream of the deleted session
		await this.syncNotifier.revalidateUser(userId);
		return { success: true };
	}
}