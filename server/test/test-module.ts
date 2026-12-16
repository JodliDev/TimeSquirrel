import { Test, TestingModuleBuilder } from "@nestjs/testing";
import { INestApplication } from "@nestjs/common";
import { AbstractLoader, ExpressLoader } from "@nestjs/serve-static";
import { AppModule } from "../src/app.module";
import { createDatabase } from "../src/database/database.provider";
import { IpThrottlerGuard } from "../src/auth/ip-throttler.guard";

/**
 * Creates the {@link AppModule} with its own empty in-memory database.
 * All requests of tests come from the same IP, so the limits per IP (see IpLimit) are only active with [ipLimits]
 */
export function createTestingModule({ ipLimits = false }: { ipLimits?: boolean } = {}): TestingModuleBuilder {
	const builder = Test.createTestingModule({
		imports: [AppModule],
	});
	if(!ipLimits) {
		builder.overrideGuard(IpThrottlerGuard).useValue({ canActivate: () => true });
	}
	return builder
		.overrideProvider("DATABASE_CONNECTION")
		.useFactory({ factory: () => createDatabase(":memory:") })
		// ServeStaticModule chooses its loader while compiling, before the testing module has an http adapter
		.overrideProvider(AbstractLoader)
		.useValue(new ExpressLoader());
}

/**
 * Initializes [app] and lets it listen on 127.0.0.1. Otherwise supertest starts the server on a random port of `::`,
 * which (on macOS) can be a port that another process already uses on 127.0.0.1. Requests of supertest (always sent to
 * 127.0.0.1) would then reach that other process.
 */
export async function startApp(app: INestApplication): Promise<void> {
	await app.listen(0, "127.0.0.1");
}
