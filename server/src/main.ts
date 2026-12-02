import { NestFactory } from '@nestjs/core';
import compression from 'compression';
import { AppModule } from './app.module';

async function bootstrap() {
	const app = await NestFactory.create(AppModule);
	app.enableCors();
	// Mostly for the web app: main.dart.js and the wasm files are several MB uncompressed
	app.use(compression());
	await app.listen(process.env.PORT ?? 20919);
}
bootstrap();
