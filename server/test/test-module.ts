import { Test, TestingModuleBuilder } from "@nestjs/testing";
import { AbstractLoader, ExpressLoader } from "@nestjs/serve-static";
import { AppModule } from "../src/app.module";
import { createDatabase } from "../src/database/database.provider";

/** Creates the {@link AppModule} with its own empty in-memory database */
export function createTestingModule(): TestingModuleBuilder {
	return Test.createTestingModule({
		imports: [AppModule],
	})
		.overrideProvider("DATABASE_CONNECTION")
		.useFactory({ factory: () => createDatabase(":memory:") })
		// ServeStaticModule chooses its loader while compiling, before the testing module has an http adapter
		.overrideProvider(AbstractLoader)
		.useValue(new ExpressLoader());
}
