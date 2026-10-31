import { DynamicModule, ForwardReference, Module, Type } from "@nestjs/common";
import { AppController } from "./app.controller";
import { AppService } from "./app.service";
import { DatabaseModule } from "./database/database.module";
import { ServeStaticModule } from "@nestjs/serve-static";
import path from "node:path";
import { UserController } from "./user.controller";
import { UserService } from "./user.service";
import { SyncController } from "./sync.controller";
import { SyncService } from "./sync.service";
import { existsSync } from "node:fs";
import { CalDavController } from "./caldav/caldav.controller";
import { CalDavService } from "./caldav/caldav.service";

const appPath = path.join(__dirname, "..", "static");
const modules: (Type | DynamicModule | Promise<DynamicModule> | ForwardReference)[] = [
	DatabaseModule
];
if(existsSync(appPath)) {
	modules.push(ServeStaticModule.forRoot({
		renderPath: "/app",
		rootPath: appPath,
	}));
}
@Module({
	imports: modules,
	controllers: [AppController, UserController, SyncController, CalDavController],
	providers: [AppService, UserService, SyncService, CalDavService],
})
export class AppModule {}
