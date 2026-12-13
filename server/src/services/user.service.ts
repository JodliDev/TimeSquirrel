import { Inject, Injectable } from "@nestjs/common";
import { Kysely } from "kysely";
import { SqliteError } from "better-sqlite3";
import { KyselyDatabase } from "../database/definitions";
import { ServerResponse } from "../ServerResponse";
import { randomBytes, randomInt } from "crypto";
import { getUserToken, hashSecret } from "../hash";
import { PaymentService } from "./payment.service";
import type { UserScope } from "../auth/scope";
import { TEAM_PERMISSION_COLUMNS, toTeamPermissions } from "../database/tables/TeamPermission";
import { DISABLE_REGISTRATIONS, IS_CLOUD } from "../environment";

export interface PaymentResponseData extends ServerResponse {
	data?: {
		demoExpiresDate: number,
		isDemo: boolean
	}
}
export type UserResponseData = PaymentResponseData & {
	data?: {
		userId: number;
		userToken: string;
	}
}
export type SessionResponse = UserResponseData & {
	data?: {
		token: string;
	}
}

export interface CalDavSessionEntry {
	sessionId: number;
	description: string;
	// Used as CalDAV password (the user name is the userId)
	token: string;
	expires: number;
}

/** A device that is connected to the sync of a user */
export interface DeviceSessionEntry {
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

const MAX_EMAIL_LENGTH = 254;

/** Only a basic check, since the address is never verified */
export function isValidEmail(email: string): boolean {
	return email.length <= MAX_EMAIL_LENGTH && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email);
}

/** Emails are stored in lower case, so that the unique index ignores the case */
export function normalizeEmail(email?: string): string {
	return typeof email === "string" ? email.trim().toLowerCase() : "";
}

/** Random user ids have at least 5 digits and fit into a signed 32 bit integer */
const MIN_USER_ID = 10_000;
const MAX_USER_ID = 2_147_483_647;
const MAX_USER_ID_ATTEMPTS = 10;

export const SessionStatus = {
	Valid: "valid",
	Invalid: "invalid",
	/** The session is valid, but the cloud sync was not paid for */
	PaymentExpired: "paymentExpired",
} as const;
export type SessionStatus = typeof SessionStatus[keyof typeof SessionStatus];

/** Result of {@link UserService.checkSession} */
export interface SessionInfo extends Pick<UserScope, "teamId" | "permissions"> {
	status: SessionStatus;
}

const INVALID_SESSION: SessionInfo = { status: SessionStatus.Invalid, teamId: null, permissions: null };

/** Maximum length of user labels */
const MAX_LABEL_LENGTH = 100;

function isUniqueConstraintError(e: unknown): boolean {
	return e instanceof SqliteError && e.code === "SQLITE_CONSTRAINT_UNIQUE";
}

function isPrimaryKeyConstraintError(e: unknown): boolean {
	return e instanceof SqliteError && (e.code === "SQLITE_CONSTRAINT_PRIMARYKEY" || e.code === "SQLITE_CONSTRAINT_UNIQUE");
}

@Injectable()
export class UserService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;
	
	@Inject(PaymentService)
	private readonly paymentService: PaymentService;
	
	constructor(
		db: Kysely<KyselyDatabase>,
		paymentService: PaymentService,
	) {
		this.db = db;
		this.paymentService = paymentService;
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
					.executeTakeFirst();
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
		return { success: true };
	}
	
	/**
	 * Stores the (optional) [email] of [userId]. An empty [email] removes the stored address.
	 */
	async saveEmail(userId: number, email?: string): Promise<ServerResponse> {
		const normalizedEmail = normalizeEmail(email);
		if(normalizedEmail && !isValidEmail(normalizedEmail)) {
			return { success: false, message: "emailInvalid" };
		}
		try {
			await this.db
				.updateTable("User")
				.set({ email: normalizedEmail || null })
				.where("userId", "=", userId)
				.execute();
		}
		catch(e) {
			if(isUniqueConstraintError(e)) {
				return { success: false, message: "emailAlreadyExists" };
			}
			throw e;
		}
		return { success: true };
	}
	
	/** Sets the label of [userId] that is shown to other team members */
	async setUserLabel(userId: number, userLabel?: string): Promise<ServerResponse> {
		if(!userLabel || userLabel.length > MAX_LABEL_LENGTH) {
			return { success: false, message: "labelInvalid" };
		}
		await this.db.updateTable("User").set({ userLabel: userLabel }).where("userId", "=", userId).execute();
		return { success: true };
	}
	
	/**
	 * Creates a user without credentials and a session for it. Further devices can only be added via join codes.
	 */
	async createUser(description?: string): Promise<SessionResponse> {
		if(DISABLE_REGISTRATIONS) {
			return { success: false, message: "errorDisabled" };
		}
		for(let attempt = 1; attempt < MAX_USER_ID_ATTEMPTS; ++attempt) {
			const userId = randomInt(MIN_USER_ID, MAX_USER_ID + 1);
			const userPassword = randomBytes(16).toString("hex");
			try {
				const paymentValues = this.paymentService.newUserValues();
				await this.db
					.insertInto("User")
					.values({ userId, userPassword, ...paymentValues })
					.execute();
				
				const { token } = await this.createSession(userId, description, false);
				return { success: true, data: { userId, userToken: getUserToken(userPassword), demoExpiresDate: paymentValues.paymentExpiresDate ?? 0, isDemo: IS_CLOUD, token } };
			}
			catch(e) {
				if(!isPrimaryKeyConstraintError(e)) {
					throw e;
				}
			}
		}
		return { success: false, message: "errorUnknown" };
	}
	
	async confirmSession(userId?: number, token?: string): Promise<ServerResponse> {
		if(!userId || !token) {
			return {
				success: false,
				message: "userIdAndTokenRequired",
			};
		}
		
		const session = await this.db
			.selectFrom("Session")
			.select(["expires"])
			.where("userId", "=", userId)
			.where("token", "=", storedToken(token, false))
			.where("isCalDav", "=", false)
			.executeTakeFirst();
		
		const now = Date.now();
		
		return {
			success: (session?.expires || 0) > now,
		};
	}
}
