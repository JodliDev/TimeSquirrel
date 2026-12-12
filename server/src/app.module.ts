import { DynamicModule, ForwardReference, Module, Type } from "@nestjs/common";
import { DatabaseModule } from "./database/database.module";
import { ServeStaticModule, ServeStaticModuleOptions } from "@nestjs/serve-static";
import { ScheduleModule } from "@nestjs/schedule";
import { ThrottlerModule } from "@nestjs/throttler";
import path from "node:path";
import { UserController } from "./user.controller";
import { UserService } from "./user.service";
import { SyncController } from "./sync.controller";
import { SyncService } from "./sync.service";
import { CalDavService } from "./caldav/caldav.service";
import { CalDavServer } from "./caldav/caldav.server";
import { JoinController } from "./join.controller";
import { JoinService } from "./join.service";
import { MailService } from "./mail.service";
import { RateLimitService } from "./rate-limit.service";
import { SessionGuard } from "./auth/session.guard";
import { PaymentService } from "./payment.service";
import { PaymentController } from "./payment.controller";
import { TeamController } from "./team.controller";
import { TeamService } from "./team.service";
import { DomainTransferService } from "./domain-transfer.service";
import { RevenueCatService } from "./revenue-cat.service";

const appPath = path.join(__dirname, "static");
/** The static homepage (copied to dist by the assets option in nest-cli.json) */
const homepagePath = path.join(__dirname, "homepage");

const staticSites: ServeStaticModuleOptions[] = [
	// Registered first, so `/` serves the homepage instead of the index.html of the web app.
	// Other files of the homepage must not share names with files of the web app (both are served from `/`)
	{ rootPath: homepagePath, renderPath: "/" },
	{ rootPath: appPath, renderPath: "/app" },
];

const modules: (Type | DynamicModule | Promise<DynamicModule> | ForwardReference)[] = [
	DatabaseModule,
	ScheduleModule.forRoot(),
	// Only the storage is used (see RateLimitService), no global limits
	ThrottlerModule.forRoot([]),
	ServeStaticModule.forRoot(...staticSites),
];
@Module({
	imports: modules,
	controllers: [UserController, SyncController, JoinController, PaymentController, TeamController],
	providers: [
		UserService,
		SyncService,
		CalDavService,
		CalDavServer,
		JoinService,
		MailService,
		RateLimitService,
		SessionGuard,
		PaymentService,
		TeamService,
		DomainTransferService,
		RevenueCatService,
	],
})
export class AppModule {}
