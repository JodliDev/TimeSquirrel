import { Logger, Provider } from '@nestjs/common';
import SQLite from 'better-sqlite3';
import { KyselyDatabase, SqlMorpheusInstructions } from './definitions';
import { DatabaseAccess, runMigration } from "sqlmorpheus";
import { Kysely, SqliteDialect } from "kysely";
import { SqliteBooleanPlugin } from "./SqliteBooleanPlugin";
import * as fs from "node:fs";
import path from "node:path";

export const DatabaseProvider: Provider = {
	provide: 'DATABASE_CONNECTION',
	useFactory: async () => {
		const folder = path.join(process.argv[1], "..", "..", "config");
		if(!fs.existsSync(folder)) {
			Logger.log(`Creating database folder at ${folder}`);
			fs.mkdirSync(folder);
		}
		
		Logger.log(`Using database at ${folder}/database.sqlite`);
		const db = new SQLite(`${folder}/database.sqlite`);
		
		const dbAccess: DatabaseAccess = {
			runReadStatement: async (query: string) => db.prepare(query).all(),
			runWriteStatement: async (query: string) => db.prepare(query).run(),
			runTransaction: async (query: string) => {
				const transaction = db.transaction(() => db.exec(query));
				transaction();
			},
			async createBackup(backupName: string): Promise<void> {
				const backupPath = `${folder}/${backupName}.sqlite`;
				await db.backup(backupPath);
			}
		}
		
		await runMigration(dbAccess, SqlMorpheusInstructions);
		// SqlMorpheus does not manage indexes. They are used for CalDAV requests
		db.exec(`
			CREATE INDEX IF NOT EXISTS SyncEntry_projectIdHash ON SyncEntry (userId, projectIdHash);
			CREATE INDEX IF NOT EXISTS SyncEntry_overrideFor ON SyncEntry (userId, overrideFor);
			CREATE INDEX IF NOT EXISTS SyncEntry_syncDate ON SyncEntry (userId, syncDate);
		`);
		
		return new Kysely<KyselyDatabase>({
			dialect: new SqliteDialect({ database: db }),
			plugins: [new SqliteBooleanPlugin()]
		});
	}
};
