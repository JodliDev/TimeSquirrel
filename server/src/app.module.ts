import { DynamicModule, ForwardReference, Module, Type } from "@nestjs/common";
import { AppController } from "./app.controller";
import { AppService } from "./app.service";
import { DatabaseModule } from "./database/database.module";
import { ServeStaticModule } from "@nestjs/serve-static";
import { ScheduleModule } from "@nestjs/schedule";
import { ThrottlerModule } from "@nestjs/throttler";
import path from "node:path";
import { UserController } from "./user.controller";
import { UserService } from "./user.service";
import { SyncController } from "./sync.controller";
import { SyncService } from "./sync.service";
import { existsSync } from "node:fs";
import { CalDavService } from "./caldav/caldav.service";
import { CalDavServer } from "./caldav/caldav.server";
import { JoinController } from "./join.controller";
import { JoinService } from "./join.service";
import { MailService } from "./mail.service";
import { RateLimitService } from "./rate-limit.service";
import { SessionGuard } from "./auth/session.guard";
import { PaymentService } from "./payment.service";
import { PaymentController } from "./payment.controller";

const appPath = path.join(__dirname, "..", "static");
const modules: (Type | DynamicModule | Promise<DynamicModule> | ForwardReference)[] = [
	DatabaseModule,
	ScheduleModule.forRoot(),
	// Only the storage is used (see RateLimitService), no global limits
	ThrottlerModule.forRoot([]),
];
if(existsSync(appPath)) {
	modules.push(ServeStaticModule.forRoot({
		renderPath: "/app",
		rootPath: appPath,
	}));
}
@Module({
	imports: modules,
	controllers: [AppController, UserController, SyncController, JoinController, PaymentController],
	providers: [
		AppService,
		UserService,
		SyncService,
		CalDavService,
		CalDavServer,
		JoinService,
		MailService,
		RateLimitService,
		SessionGuard,
		PaymentService,
	],
})
export class AppModule {}
