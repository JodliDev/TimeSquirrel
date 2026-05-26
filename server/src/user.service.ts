import { Inject, Injectable } from "@nestjs/common";
import { Kysely } from "kysely";
import { KyselyDatabase } from "./database/definitions";
import * as bcrypt from "bcrypt";
import { ServerResponse } from "./ServerResponse";

export interface LoginResponse extends ServerResponse {
	userId?: number;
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
	
	async login(userName?: string, password?: string): Promise<LoginResponse> {
		if (!userName || !password) {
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
		
		return {
			success: true,
			userId: user.userId,
		};
	}
}
