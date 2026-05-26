import { Module } from "@nestjs/common";
import { AppController } from "./app.controller";
import { AppService } from "./app.service";
import { DatabaseModule } from "./database/database.module";
import { ServeStaticModule } from "@nestjs/serve-static";
import path from "node:path";
import { UserController } from "./user.controller";
import { UserService } from "./user.service";

@Module({
	imports: [
		DatabaseModule,
		ServeStaticModule.forRoot({
			rootPath: path.join(__dirname, "..", "static"),
		}),
	],
	controllers: [AppController, UserController],
	providers: [AppService, UserService],
})
export class AppModule {}
