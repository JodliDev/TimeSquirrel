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
import { CalDavServer } from "./caldav/caldav.server";
import { CalDavService } from "./caldav/caldav.service";
import { CalDavWriteService } from "./caldav/caldav-write.service";
import { CalDavSourceService } from "./caldav/caldav-source.service";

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
	controllers: [AppController, UserController, SyncController],
	providers: [AppService, UserService, SyncService, CalDavSourceService, CalDavService, CalDavWriteService, CalDavServer],
})
export class AppModule {}
