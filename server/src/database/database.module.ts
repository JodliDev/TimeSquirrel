import { Module, Global } from '@nestjs/common';
import { DatabaseProvider } from './database.provider';
import { MigratorService } from './migrator.service';

@Global()
@Module({
  providers: [DatabaseProvider, MigratorService],
  exports: ['DATABASE_CONNECTION'],
})
export class DatabaseModule {}
