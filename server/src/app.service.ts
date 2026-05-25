import { Inject, Injectable } from '@nestjs/common';
import { Kysely } from 'kysely';
import { KyselyDatabase } from './database/definitions';
import * as bcrypt from 'bcrypt';

@Injectable()
export class AppService {
	constructor(
		@Inject('DATABASE_CONNECTION') private readonly db: Kysely<KyselyDatabase>,
	) {}

	getHello(): string {
		return 'Hello World!';
	}

	async login(userName?: string, password?: string) {
		if (!userName || !password) {
			return {
				success: false,
				message: 'Username and password are required',
			};
		}

		const user = await this.db
			.selectFrom('User')
			.selectAll()
			.where('userName', '=', userName)
			.executeTakeFirst();

		if (!user) {
			return {
				success: false,
				message: 'Invalid username or password',
			};
		}

		const isPasswordValid = await bcrypt.compare(password, user.password);

		if (!isPasswordValid) {
			return {
				success: false,
				message: 'Invalid username or password',
			};
		}

		return {
			success: true,
			message: 'Login successful',
			user: {
				userId: user.userId,
				userName: user.userName,
			},
		};
	}
}
