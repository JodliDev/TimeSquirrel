import { Module, Global } from '@nestjs/common';
import { DatabaseProvider } from './database.provider';

@Global()
@Module({
	providers: [DatabaseProvider],
	exports: ['DATABASE_CONNECTION'],
})
export class DatabaseModule {
}
