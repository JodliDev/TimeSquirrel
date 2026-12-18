import { NestFactory } from '@nestjs/core';
import { NestExpressApplication } from '@nestjs/platform-express';
import compression from 'compression';
import { AppModule } from './app.module';
import { PORT, TRUST_PROXY } from "./environment";

async function bootstrap() {
	const app = await NestFactory.create<NestExpressApplication>(AppModule);
	// Behind a reverse proxy, the IP of the client is read from X-Forwarded-For (needed for the limits per IP)
	if(TRUST_PROXY !== undefined) {
		app.set("trust proxy", TRUST_PROXY);
	}
	app.enableCors();
	// Mostly for the web app: main.dart.js and the wasm files are several MB uncompressed
	app.use(compression({
		// Compression would hold back the events of a stream until enough data is collected (see SyncNotifier)
		filter: (req, res) => !String(res.getHeader("Content-Type") ?? "").startsWith("text/event-stream")
			&& compression.filter(req, res),
	}));
	await app.listen(PORT);
}
bootstrap();
