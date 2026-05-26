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

@Injectable()
export class UserService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;
	
	constructor(
		db: Kysely<KyselyDatabase>,
	) {
		this.db = db;
	}
	
	async login(userName?: string, password?: string, description?: string): Promise<LoginResponse> {
		if(!userName || !password) {
			return {
				success: false,
				message: "Username and password are required",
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
				message: "Invalid username or password",
			};
		}
		
		const isPasswordValid = await bcrypt.compare(password, user.password);
		
		if(!isPasswordValid) {
			return {
				success: false,
				message: 'Invalid username or password',
			};
		}

		const token = randomBytes(32).toString("hex");
		const expires = new Date();
		expires.setMonth(expires.getMonth() + 6);

		await this.db
			.insertInto("Session")
			.values({
				userId: user.userId,
				token: token,
				expires: expires.getTime(),
				description: description || "",
			})
			.execute();
		
		return {
			success: true,
			userId: user.userId,
			token: token,
		};
	}
	
	async register(userName?: string, password?: string): Promise<ServerResponse> {
		if(!userName || !password) {
			return {
				success: false,
				message: "Username and password are required",
			};
		}
		
		if(userName.length < 5) {
			return {
				success: false,
				message: "Username should have at least 5 characters",
			};
		}
		
		if(/[^a-zA-Z0-9]/.test(userName)) {
			return {
				success: false,
				message: "Username should use no special characters",
			};
		}
		
		if(password.length < 8) {
			return {
				success: false,
				message: "Password should have at least 8 characters",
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
		catch (error) {
			return {
				success: false,
				message: "Failed to create user",
			};
		}
		
		return {
			success: true
		};
	}
	
	async confirmSession(userId?: number, token?: string): Promise<ServerResponse> {
		if (userId === undefined || userId === null || !token) {
			return {
				success: false,
				message: "userId and token are required",
			};
		}
		
		const session = await this.db
			.selectFrom("Session")
			.selectAll()
			.where("userId", "=", userId)
			.where("token", "=", token)
			.executeTakeFirst();
		
		if (!session) {
			return {
				success: false,
			};
		}
		
		const now = Date.now();
		if (session.expires < now) {
			return {
				success: false,
			};
		}
		
		return {
			success: true,
		};
	}
}
