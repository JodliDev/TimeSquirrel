import { DynamicModule, ForwardReference, Module, Type } from "@nestjs/common";
import { DatabaseModule } from "./database/database.module";
import { ServeStaticModule, ServeStaticModuleOptions } from "@nestjs/serve-static";
import { ScheduleModule } from "@nestjs/schedule";
import { ThrottlerModule } from "@nestjs/throttler";
import path from "node:path";
import { UserController } from "./controller/user.controller";
import { UserService } from "./services/user.service";
import { SyncController } from "./controller/sync.controller";
import { SyncService } from "./services/sync.service";
import { CalDavService } from "./services/caldav.service";
import { CalDavServer } from "./caldav/caldav.server";
import { JoinController } from "./controller/join.controller";
import { JoinService } from "./services/join.service";
import { MailService } from "./services/mail.service";
import { RateLimitService } from "./services/rate-limit.service";
import { SessionGuard } from "./auth/session.guard";
import { PaymentService } from "./services/payment.service";
import { TeamController } from "./controller/team.controller";
import { TeamService } from "./services/team.service";
import { RevenueCatService } from "./services/revenue-cat.service";
import { IP_THROTTLER } from "./auth/ip-throttler.guard";
import { SessionController } from "./controller/session.controller";
import { CalDavSessionController } from "./controller/caldavSessions.controller";
import { ShareController } from "./controller/share.controller";
import { ShareService } from "./services/share.service";
import { SessionService } from "./services/session.service";
import { SyncNotifier } from "./services/sync-notifier.service";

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
	// Only applies to routes with IpLimit, which also sets the limit of each route.
	// RateLimitService uses the same storage for its limits per user
	ThrottlerModule.forRoot([{ name: IP_THROTTLER, limit: 60, ttl: 60 * 1000 }]),
	ServeStaticModule.forRoot(...staticSites),
];
@Module({
	imports: modules,
	controllers: [UserController, SyncController, JoinController, TeamController, SessionController, CalDavSessionController, ShareController],
	providers: [
		UserService,
		SyncService,
		SyncNotifier,
		SessionService,
		CalDavService,
		CalDavServer,
		JoinService,
		MailService,
		RateLimitService,
		SessionGuard,
		PaymentService,
		TeamService,
		RevenueCatService,
		ShareService,
	],
})
export class AppModule {}
