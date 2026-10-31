import { NestFactory } from '@nestjs/core';
import { AppModule } from './app.module';
import { CalDavServer } from "./caldav/caldav.server";

async function bootstrap() {
	const app = await NestFactory.create(AppModule);
	// Needs to be registered before the CORS middleware, which answers all OPTIONS requests itself
	app.use(app.get(CalDavServer).middleware);
	app.enableCors();
	await app.listen(process.env.PORT ?? 3000);
}
bootstrap();
