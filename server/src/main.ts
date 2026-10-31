import { NestFactory } from '@nestjs/core';
import { AppModule } from './app.module';
import type { NextFunction, Request, Response } from "express";
import { CALDAV_PATH, sendCalDavOptions } from "./caldav/caldav.controller";

async function bootstrap() {
	const app = await NestFactory.create(AppModule);
	// The CORS middleware answers all OPTIONS requests itself, but CalDAV clients need the DAV headers
	app.use(CALDAV_PATH, (req: Request, res: Response, next: NextFunction) => req.method === "OPTIONS" ? sendCalDavOptions(res) : next());
	app.enableCors();
	await app.listen(process.env.PORT ?? 3000);
}
bootstrap();
