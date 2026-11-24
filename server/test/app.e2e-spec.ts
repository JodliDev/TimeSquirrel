import { describe, it, beforeEach, afterEach } from 'vitest';
import { TestingModule } from '@nestjs/testing';
import { INestApplication } from '@nestjs/common';
import request from 'supertest';
import { App } from 'supertest/types';
import { Kysely } from 'kysely';
import { KyselyDatabase } from '../src/database/definitions';
import { createTestingModule } from './test-module';

describe('AppController (e2e)', () => {
	let app: INestApplication<App>;
	let db: Kysely<KyselyDatabase>;
	
	beforeEach(async () => {
		const moduleFixture: TestingModule = await createTestingModule().compile();
		
		app = moduleFixture.createNestApplication();
		await app.init();
		db = moduleFixture.get('DATABASE_CONNECTION');
	});
	
	it('/ (GET)', () => {
		return request(app.getHttpServer())
			.get('/')
			.expect(200)
			.expect('Hello World!');
	});
	
	afterEach(async () => {
		await app.close();
		await db.destroy();
	});
});
