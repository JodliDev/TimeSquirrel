import { Module } from "@nestjs/common";
import { AppController } from "./app.controller";
import { AppService } from "./app.service";
import { DatabaseModule } from "./database/database.module";
import { ServeStaticModule } from "@nestjs/serve-static";
import path from "node:path";
import { LoginController } from "./login.controller";
import { UserService } from "./user.service";

@Module({
	imports: [
		DatabaseModule,
		ServeStaticModule.forRoot({
			rootPath: path.join(__dirname, "..", "static"),
		}),
	],
	controllers: [AppController, LoginController],
	providers: [AppService, UserService],
})
export class AppModule {}
