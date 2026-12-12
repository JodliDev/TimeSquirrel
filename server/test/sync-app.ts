import { expect } from "vitest";
import { TestingModule } from "@nestjs/testing";
import { INestApplication } from "@nestjs/common";
import request from "supertest";
import { App } from "supertest/types";
import { Kysely } from "kysely";
import { KyselyDatabase } from "../src/database/definitions";
import { MailService } from "../src/services/mail.service";
import { createTestingModule } from "./test-module";

/** @param mailService replaces the {@link MailService}, e.g. to read sent emails */
export function createSyncApp(mailService?: Pick<MailService, "send">) {
	let app: INestApplication<App>;
	let db: Kysely<KyselyDatabase>;
	let moduleFixture: TestingModule;
	
	async function post(path: string, body: object, expectedStatus: number = 201) {
		const res = await request(app.getHttpServer()).post(path).send(body).expect(expectedStatus);
		return res.body;
	}
	async function createUser(): Promise<{ userId: number; userToken: string; token: string }> {
		const body = await post("/api/createUser", { description: "existing" });
		expect(body.success).toBe(true);
		return body.data;
	}
	
	async function requestJoin(): Promise<{ joinSecret: string; joinCode: string }> {
		const body = await post("/api/join/request", { newDescription: "new device" });
		expect(body.success).toBe(true);
		return body.data;
	}
	
	return {
		init: async() => {
			const builder = createTestingModule();
			if(mailService) {
				builder.overrideProvider(MailService).useValue(mailService);
			}
			moduleFixture = await builder.compile();
			
			app = moduleFixture.createNestApplication();
			await app.init();
			db = moduleFixture.get("DATABASE_CONNECTION");
		},
		close: async() => {
			await app.close();
			await db.destroy();
		},
		/** The in-memory database of the app. Only available after {@link init} */
		get db() {
			return db;
		},
		/** Only available after {@link init} */
		get app() {
			return app;
		},
		/** Only available after {@link init} */
		get module() {
			return moduleFixture;
		},
		post, createUser, requestJoin };
}
