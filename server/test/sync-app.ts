import { expect } from "vitest";
import { Test, TestingModule } from "@nestjs/testing";
import { INestApplication } from "@nestjs/common";
import request from "supertest";
import { App } from "supertest/types";
import { AppModule } from "../src/app.module";
import { MailService } from "../src/mail.service";

/** @param mailService replaces the {@link MailService}, e.g. to read sent emails */
export function createSyncApp(mailService?: Pick<MailService, "send">) {
	let app: INestApplication<App>;
	
	async function post(path: string, body: object) {
		const res = await request(app.getHttpServer()).post(path).send(body).expect(201);
		return res.body;
	}
	async function createUser(): Promise<{ userId: number; token: string }> {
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
			const builder = Test.createTestingModule({
				imports: [AppModule],
			});
			if(mailService) {
				builder.overrideProvider(MailService).useValue(mailService);
			}
			const moduleFixture: TestingModule = await builder.compile();
			
			app = moduleFixture.createNestApplication();
			await app.init();
		},
		close: async() => {
			await app.close();
		},
		post, createUser, requestJoin };
}
