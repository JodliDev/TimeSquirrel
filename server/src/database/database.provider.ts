import { Logger, Provider } from '@nestjs/common';
import SQLite from 'better-sqlite3';
import { KyselyDatabase, SqlMorpheusInstructions } from './definitions';
import { DatabaseAccess, runMigration } from "sqlmorpheus";
import { Kysely, SqliteDialect } from "kysely";
import { SqliteBooleanPlugin } from "./SqliteBooleanPlugin";
import * as fs from "node:fs";
import path from "node:path";

/**
 * Opens (and migrates) the SQLite database.
 * @param filename filename of the database file to open (use ":memory:" for an in-memory database).
 * @param backupFolder folder that migration backups are written to. No backups are created if undefined.
 */
export async function createDatabase(filename: string, backupFolder?: string): Promise<Kysely<KyselyDatabase>> {
	const db = new SQLite(filename);
	
	const useWal = process.env.USE_SQLITE_WAL?.trim().toLowerCase();
	if(!!useWal && useWal !== "false" && useWal !== "0") {
		// WAL lets reads run concurrently with a write and needs far fewer fsyncs per commit
		db.pragma("journal_mode = WAL");
		db.pragma("synchronous = NORMAL");
		db.pragma("busy_timeout = 5000");
	}

	const dbAccess: DatabaseAccess = {
		runReadStatement: async (query: string) => db.prepare(query).all(),
		runWriteStatement: async (query: string) => db.prepare(query).run(),
		runTransaction: async (query: string) => {
			const transaction = db.transaction(() => db.exec(query));
			transaction();
		},
		createBackup: backupFolder === undefined ? undefined : async (backupName: string): Promise<void> => {
			await db.backup(`${backupFolder}/${backupName}.sqlite`);
		},
	};

	await runMigration(dbAccess, SqlMorpheusInstructions);

	return new Kysely<KyselyDatabase>({
		dialect: new SqliteDialect({ database: db }),
		plugins: [new SqliteBooleanPlugin()]
	});
}

export const DatabaseProvider: Provider = {
	provide: 'DATABASE_CONNECTION',
	useFactory: async () => {
		const folder = path.join(process.argv[1], "..", "..", "config");
		if(!fs.existsSync(folder)) {
			Logger.log(`Creating database folder at ${folder}`);
			fs.mkdirSync(folder);
		}

		Logger.log(`Using database at ${folder}/database.sqlite`);
		return createDatabase(`${folder}/database.sqlite`, folder);
	}
};
