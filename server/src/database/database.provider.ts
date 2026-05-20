import { Provider } from '@nestjs/common';
import Database from 'better-sqlite3';
import type { Kysely } from 'kysely';
import { Database as DatabaseType } from './types';

export const DatabaseProvider: Provider = {
  provide: 'DATABASE_CONNECTION',
  useFactory: async () => {
    const kysely = await (eval(`import('kysely')`) as Promise<any>);
    const Kysely = kysely.Kysely;
    const SqliteDialect = kysely.SqliteDialect;
    const dialect = new SqliteDialect({
      database: new Database('database.db'),
    });

    const db = new Kysely({
      dialect,
    });
    return db as unknown as Kysely<DatabaseType>;
  },
};
