import { Test, TestingModuleBuilder } from "@nestjs/testing";
import { AppModule } from "../src/app.module";
import { createDatabase } from "../src/database/database.provider";

/** Creates the {@link AppModule} with its own empty in-memory database */
export function createTestingModule(): TestingModuleBuilder {
	return Test.createTestingModule({
		imports: [AppModule],
	})
		.overrideProvider("DATABASE_CONNECTION")
		.useFactory({ factory: () => createDatabase(":memory:") });
}
