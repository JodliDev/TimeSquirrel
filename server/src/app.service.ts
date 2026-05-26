import { Inject, Injectable } from "@nestjs/common";
import { Kysely } from "kysely";
import { KyselyDatabase } from "./database/definitions";

@Injectable()
export class AppService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;
	
	constructor(
		db: Kysely<KyselyDatabase>,
	) {
		this.db = db;
	}

	getHello(): string {
		return "Hello World!";
	}
}
