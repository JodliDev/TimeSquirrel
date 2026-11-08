import { Inject, Injectable } from "@nestjs/common";
import { Kysely } from "kysely";
import { KyselyDatabase } from "./database/definitions";
import * as bcrypt from "bcrypt";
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

const ONE_DAY = 24 * 60 * 60 * 1000;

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
	 * Returns true if [token] belongs to a valid session of [userId] that is not a CalDAV session.
	 * Expired sessions are deleted.
	 */
	async checkSession(userId?: number, token?: string): Promise<boolean> {
		return (await this.findValidSession(userId, token, false)) !== undefined;
	}
	
	/**
	 * Returns true if [token] belongs to a valid CalDAV session of [userId].
	 * Expired sessions are deleted, valid ones are extended (at most once a day).
	 */
	async checkCalDavSession(userId?: number, token?: string): Promise<boolean> {
		const session = await this.findValidSession(userId, token, true);
		if(!session) {
			return false;
		}
		const newExpiry = this.getNewExpiry();
		if(newExpiry - session.expires > ONE_DAY) {
			await this.db
				.updateTable("Session")
				.set({ expires: newExpiry })
				.where("sessionId", "=", session.sessionId)
				.execute();
		}
		return true;
	}
	
	private async findValidSession(userId: number | undefined, token: string | undefined, isCalDav: boolean) {
		if(!userId || !token) {
			return undefined;
		}
		
		const session = await this.db
			.selectFrom("Session")
			.select(["sessionId", "expires"])
			.where("userId", "=", userId)
			.where("token", "=", token)
			.where("isCalDav", "=", isCalDav)
			.executeTakeFirst();
		
		if(!session) {
			return undefined;
		}
		if(session.expires > Date.now()) {
			return session;
		}
		await this.db.deleteFrom("Session")
			.where("sessionId", "=", session.sessionId)
			.executeTakeFirst();
		return undefined;
	}
	
	async login(userName?: string, password?: string, description?: string): Promise<LoginResponse> {
		if(!userName || !password) {
			return {
				success: false,
				message: "usernameAndPasswordRequired",
			};
		}
		
		const user = await this.db
			.selectFrom("User")
			.selectAll()
			.where("userName", "=", userName)
			.executeTakeFirst();
		
		if(!user) {
			return {
				success: false,
				message: "invalidUsernameOrPassword",
			};
		}
		
		const isPasswordValid = await bcrypt.compare(password, user.password);
		
		if(!isPasswordValid) {
			return {
				success: false,
				message: 'invalidUsernameOrPassword',
			};
		}

		const { token } = await this.createSession(user.userId, description, false);
		
		return {
			success: true,
			data: {
				userId: user.userId,
				token: token,
			}
		};
	}
	
	private async createSession(userId: number, description: string | undefined, isCalDav: boolean): Promise<CalDavSessionEntry> {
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
	
	async register(userName?: string, password?: string): Promise<ServerResponse> {
		if(!userName || !password) {
			return {
				success: false,
				message: "usernameAndPasswordRequired",
			};
		}
		
		if(userName.length < 5) {
			return {
				success: false,
				message: "usernameTooShort",
			};
		}
		
		if(/[^a-zA-Z0-9]/.test(userName)) {
			return {
				success: false,
				message: "usernameNoSpecialCharacters",
			};
		}
		
		if(password.length < 8) {
			return {
				success: false,
				message: "passwordTooShort",
			};
		}
		
		const hashedPassword = await bcrypt.hash(password, 10);
		
		try {
			await this.db
				.insertInto("User")
				.values({
					userName: userName,
					password: hashedPassword,
				})
				.execute();
		}
		catch(error) {
			return {
				success: false,
				message: "failedToCreateUser",
			};
		}
		
		return {
			success: true
		};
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
