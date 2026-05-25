import { Module } from '@nestjs/common';
import { AppController } from './app.controller';
import { AppService } from './app.service';
import { DatabaseModule } from './database/database.module';
import { ServeStaticModule } from "@nestjs/serve-static";
import path from "node:path";

@Module({
	imports: [
		DatabaseModule,
		ServeStaticModule.forRoot({
			rootPath: path.join(__dirname, "..", "static"),
		}),
	],
	controllers: [AppController],
	providers: [AppService],
})
export class AppModule {}
