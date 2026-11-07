import { INestApplication } from "@nestjs/common";
import { CalDavServer } from "./caldav/caldav.server";

/**
 * Registers the middlewares that are not managed by Nest. Used by `main.ts` and the e2e tests
 */
export function configureApp(app: INestApplication): void {
	// Needs to be registered before the CORS middleware, which answers all OPTIONS requests itself
	app.use(app.get(CalDavServer).middleware);
	app.enableCors();
}
