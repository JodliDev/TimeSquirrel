import { Inject, Injectable } from "@nestjs/common";
import { Kysely } from "kysely";
import { SqliteError } from "better-sqlite3";
import { KyselyDatabase } from "./database/definitions";
import { ServerResponse } from "./ServerResponse";
import { randomBytes } from "crypto";

export interface LoginResponse extends ServerResponse {
	userId?: number;
	token?: string;
}

export interface CalDavSessionEntry {
	sessionId: number;
	description: string;
	// Used as CalDAV password (the user name is the userId)
	token: string;
	expires: number;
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

function isUniqueConstraintError(e: unknown): boolean {
	return e instanceof SqliteError && e.code === "SQLITE_CONSTRAINT_UNIQUE";
}

@Injectable()
export class UserService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;
	
	constructor(
		db: Kysely<KyselyDatabase>,
	) {
		this.db = db;
	}
	
	getNewExpiry(): number {
		const expires = new Date();
		expires.setMonth(expires.getMonth() + 6);
		return expires.getTime();
	}
	/**
	 * Checks if a valid session exists. Expired sessions are deleted.
	 * @param userId id of the user that should be checked. Session will be rejected if undefined
	 * @param token token string of the session. Session will be rejected if undefined
	 * @param isCalDav Whether the session has to be a CalDav session (CalDav sessions cannot be used for anything else).
	 */
	async checkSession(userId?: number, token?: string, isCalDav: boolean = false): Promise<boolean> {
		if(!userId || !token) {
			return false;
		}
		
		const session = await this.db
			.selectFrom("Session")
			.select(["sessionId", "expires"])
			.where("userId", "=", userId)
			.where("token", "=", token)
			.where("isCalDav", "=", isCalDav)
			.executeTakeFirst();
		
		const now = Date.now();
		
		if((session?.expires || 0) > now) {
			if(isCalDav) {
				await this.db
					.updateTable("Session")
					.set({
						lastSync: now,
						expires: this.getNewExpiry(),
					})
					.where("userId", "=", userId)
					.where("token", "=", token!)
					.execute();
			}
			return true;
		}
		else {
			if(session) {
				await this.db.deleteFrom("Session")
					.where("sessionId", "=", session.sessionId)
					.executeTakeFirst();
			}
			return false;
		}
	}
	
	async createSession(userId: number, description: string | undefined, isCalDav: boolean): Promise<CalDavSessionEntry> {
		const token = randomBytes(32).toString("hex");
		const expires = this.getNewExpiry();
		const result = await this.db
			.insertInto("Session")
			.values({
				userId,
				token,
				expires,
				description: description || "",
				isCalDav,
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
	 * Returns all CalDAV sessions of [userId]. Requires a valid (non CalDAV) session.
	 */
	async listCalDavSessions(userId?: number, token?: string): Promise<ServerResponse> {
		if(!(await this.checkSession(userId, token))) {
			return { success: false, message: "errorNoPermission" };
		}
		const sessions: CalDavSessionEntry[] = await this.db
			.selectFrom("Session")
			.select(["sessionId", "description", "token", "expires"])
			.where("userId", "=", userId!)
			.where("isCalDav", "=", true)
			.where("expires", ">", Date.now())
			.orderBy("sessionId")
			.execute();
		return { success: true, data: sessions };
	}
	
	/**
	 * Creates a new CalDAV session for [userId]. Requires a valid (non CalDAV) session.
	 */
	async createCalDavSession(userId?: number, token?: string, description?: string): Promise<ServerResponse> {
		if(!(await this.checkSession(userId, token))) {
			return { success: false, message: "errorNoPermission" };
		}
		return { success: true, data: await this.createSession(userId!, description, true) };
	}
	
	/**
	 * Deletes the CalDAV session [sessionId] of [userId]. Requires a valid (non CalDAV) session.
	 */
	async deleteCalDavSession(userId?: number, token?: string, sessionId?: number): Promise<ServerResponse> {
		if(!(await this.checkSession(userId, token))) {
			return { success: false, message: "errorNoPermission" };
		}
		if(!sessionId) {
			return { success: false, message: "sessionIdRequired" };
		}
		await this.db
			.deleteFrom("Session")
			.where("sessionId", "=", sessionId)
			.where("userId", "=", userId!)
			.where("isCalDav", "=", true)
			.execute();
		return { success: true };
	}
	
	/**
	 * Stores the (optional) [email] of [userId]. An empty [email] removes the stored address.
	 * Requires a valid (non CalDAV) session.
	 */
	async saveEmail(userId?: number, token?: string, email?: string): Promise<ServerResponse> {
		if(!(await this.checkSession(userId, token))) {
			return { success: false, message: "errorNoPermission" };
		}
		const normalizedEmail = normalizeEmail(email);
		if(normalizedEmail && !isValidEmail(normalizedEmail)) {
			return { success: false, message: "emailInvalid" };
		}
		try {
			await this.db
				.updateTable("User")
				.set({ email: normalizedEmail || null })
				.where("userId", "=", userId!)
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
	
	/**
	 * Creates a user without credentials and a session for it. Further devices can only be added via join codes.
	 */
	async createUser(description?: string): Promise<LoginResponse> {
		const result = await this.db
			.insertInto("User")
			.values({
				userName: randomBytes(16).toString("hex"),
			})
			.executeTakeFirst();
		const userId = Number(result.insertId);
		const { token } = await this.createSession(userId, description, false);
		return { success: true, data: { userId, token } };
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
			.where("token", "=", token)
			.executeTakeFirst();
		
		const now = Date.now();
		
		return {
			success: (session?.expires || 0) > now,
		};
	}
}
