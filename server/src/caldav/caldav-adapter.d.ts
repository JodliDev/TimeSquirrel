declare module "caldav-adapter" {
	import { Middleware } from "koa";

	/** See https://github.com/forwardemail/caldav-adapter (the package has no type definitions) */
	export default function caldavAdapter(options: {
		authenticate: (ctx: any, credentials: { username: string; password: string; principalId?: string }) => Promise<unknown>;
		authRealm?: string;
		caldavRoot?: string;
		calendarRoot?: string;
		principalRoot?: string;
		disableWellKnown?: boolean;
		logEnabled?: boolean;
		data: Record<string, (...args: any[]) => unknown>;
	}): Middleware;
}
