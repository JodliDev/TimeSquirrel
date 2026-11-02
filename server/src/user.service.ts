import { Inject, Injectable } from "@nestjs/common";
import { Kysely } from "kysely";
import { KyselyDatabase } from "./database/definitions";
import * as bcrypt from "bcrypt";
import { ServerResponse } from "./ServerResponse";
import { randomBytes } from "crypto";

export interface CalDavLogin {
	userId: number;
	sessionId: number;
	lastSync: number;
}

export interface LoginResponse extends ServerResponse {
	userId?: number;
	token?: string;
}

@Injectable()
export class UserService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;
	
	constructor(db: Kysely<KyselyDatabase>) {
		this.db = db;
	}
	
	getNewExpiry(): number {
		const expires = new Date();
		expires.setMonth(expires.getMonth() + 6);
		return expires.getTime();
	}
	async checkSession(userId?: number, token?: string, calDav: boolean = false): Promise<boolean> {
		return !!(await this.getValidSession(userId, token, calDav));
	}
	
	/**
	 * Returns the session for [userId] and [token] if it exists and has not expired. Expired sessions are removed.
	 * @param calDav Whether to look for a CalDAV session or an app session
	 */
	private async getValidSession(userId: number | undefined, token: string | undefined, calDav: boolean) {
		if(!userId || !token) {
			return undefined;
		}
		
		const session = await this.db
			.selectFrom("Session")
			.select(["sessionId", "expires", "lastSync"])
			.where("userId", "=", userId)
			.where("token", "=", token)
			.where("calDav", "=", calDav)
			.executeTakeFirst();
		
		const now = Date.now();
		
		if((session?.expires || 0) > now) {
			return session;
		}
		else {
			if(session) {
				await this.db.deleteFrom("Session")
					.where("sessionId", "=", session.sessionId)
					.executeTakeFirst();
			}
			return undefined;
		}
	}
	
	/**
	 * Checks the credentials of a calendar app (user name and the token of a CalDAV session)
	 * and extends the expiry of the session if it is valid.
	 */
	async checkCalDavLogin(userName: string, token: string): Promise<CalDavLogin | undefined> {
		const user = await this.db
			.selectFrom("User")
			.select("userId")
			.where("userName", "=", userName)
			.executeTakeFirst();
		const session = await this.getValidSession(user?.userId, token, true);
		if(!user || !session) {
			return undefined;
		}
		
		// Only write when it actually makes a difference, CalDAV clients poll often
		const expires = this.getNewExpiry();
		if(expires - session.expires > 1000 * 60 * 60 * 24) {
			await this.db
				.updateTable("Session")
				.set({ expires })
				.where("sessionId", "=", session.sessionId)
				.execute();
		}
		return {
			userId: user.userId,
			sessionId: session.sessionId,
			lastSync: session.lastSync ?? 0,
		};
	}
	
	async updateSessionLastSync(sessionId: number, lastSync: number): Promise<void> {
		await this.db
			.updateTable("Session")
			.set({ lastSync })
			.where("sessionId", "=", sessionId)
			.execute();
	}
	
	private async createSession(userId: number, description: string, calDav: boolean): Promise<string> {
		const token = randomBytes(32).toString("hex");
		
		await this.db
			.insertInto("Session")
			.values({
				userId: userId,
				token: token,
				expires: this.getNewExpiry(),
				description: description,
				calDav: calDav,
			})
			.execute();
		
		return token;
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

		const token = await this.createSession(user.userId, description || "", false);
		
		return {
			success: true,
			data: {
				userId: user.userId,
				token: token,
			}
		};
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
			.where("calDav", "=", false)
			.executeTakeFirst();
		
		const now = Date.now();
		
		return {
			success: (session?.expires || 0) > now,
		};
	}
	
	/**
	 * Creates a login for a calendar app. The returned token is used as password together with the user name.
	 * It can not be retrieved again.
	 */
	async createCalDavLogin(userId?: number, token?: string, description?: string): Promise<ServerResponse> {
		if(!(await this.checkSession(userId, token))) {
			return {
				success: false,
				message: "errorNoPermission",
			};
		}
		
		const user = await this.db
			.selectFrom("User")
			.select("userName")
			.where("userId", "=", userId!)
			.executeTakeFirstOrThrow();
		
		return {
			success: true,
			data: {
				userName: user.userName,
				password: await this.createSession(userId!, description || "CalDAV", true),
			}
		};
	}
	
	/**
	 * Returns the logins of calendar apps (without their tokens)
	 */
	async getCalDavLogins(userId?: number, token?: string): Promise<ServerResponse> {
		if(!(await this.checkSession(userId, token))) {
			return {
				success: false,
				message: "errorNoPermission",
			};
		}
		
		const sessions = await this.db
			.selectFrom("Session")
			.select(["sessionId", "description", "lastSync"])
			.where("userId", "=", userId!)
			.where("calDav", "=", true)
			.orderBy("sessionId")
			.execute();
		return {
			success: true,
			data: sessions.map(session => ({ id: session.sessionId, description: session.description, lastSync: session.lastSync || null })),
		};
	}
	
	async deleteCalDavLogin(userId?: number, token?: string, id?: number): Promise<ServerResponse> {
		if(!(await this.checkSession(userId, token))) {
			return {
				success: false,
				message: "errorNoPermission",
			};
		}
		
		await this.db
			.deleteFrom("Session")
			.where("sessionId", "=", id ?? 0)
			.where("userId", "=", userId!)
			.where("calDav", "=", true)
			.execute();
		return {
			success: true,
		};
	}
}
