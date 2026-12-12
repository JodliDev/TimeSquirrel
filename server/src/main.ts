import { NestFactory } from '@nestjs/core';
import compression from 'compression';
import { AppModule } from './app.module';
import { PORT } from "./environment";

async function bootstrap() {
	const app = await NestFactory.create(AppModule);
	app.enableCors();
	// Mostly for the web app: main.dart.js and the wasm files are several MB uncompressed
	app.use(compression());
	await app.listen(PORT);
}
bootstrap();
