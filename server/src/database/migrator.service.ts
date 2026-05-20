import { Injectable, OnModuleInit, Inject, Logger } from '@nestjs/common';
import type { Kysely } from 'kysely';
import { Database } from './types';
import * as create_user_table from './migrations/20260520103400_create_user_table';

@Injectable()
export class MigratorService implements OnModuleInit {
  private readonly logger = new Logger(MigratorService.name);

  constructor(@Inject('DATABASE_CONNECTION') private db: Kysely<Database>) {}

  async onModuleInit() {
    await this.migrateToLatest();
  }

  async migrateToLatest() {
    const kyselyMigration = await (eval(`import('kysely/migration')`) as Promise<any>);
    const Migrator = kyselyMigration.Migrator;
    const migrator = new Migrator({
      db: this.db,
      provider: new CustomMigrationProvider(),
    });

    const { error, results } = await migrator.migrateToLatest();

    results?.forEach((it) => {
      if (it.status === 'Success') {
        this.logger.log(`migration "${it.migrationName}" was executed successfully`);
      } else if (it.status === 'Error') {
        this.logger.error(`failed to execute migration "${it.migrationName}"`);
      }
    });

    if (error) {
      this.logger.error('failed to migrate');
      this.logger.error(error);
      process.exit(1);
    }
  }
}

class CustomMigrationProvider {
  async getMigrations(): Promise<Record<string, any>> {
    return {
      '20260520103400_create_user_table': create_user_table,
    };
  }
}
