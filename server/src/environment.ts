function isEnabled(value: string | undefined): boolean {
	const normalized = value?.trim().toLowerCase();
	return !!normalized && normalized !== "false" && normalized !== "0";
}

/**
 * Parses the configuration from [env]. The server reads it once when it starts (see the exports below).
 * Tests replace the exports with getters that call this on every access, so they can change the environment
 * (see test/environment.setup.ts).
 */
export function readEnvironment(env: NodeJS.ProcessEnv = process.env) {
	return {
		IS_CLOUD: isEnabled(env.IS_CLOUD),
		PORT: env.PORT ?? 20919,
		DISABLE_REGISTRATIONS: isEnabled(env.DISABLE_REGISTRATIONS),
		USE_SQLITE_WAL: isEnabled(env.USE_SQLITE_WAL),
		TRUST_PROXY: env.TRUST_PROXY,
		SMTP_HOST: env.SMTP_HOST,
		SMTP_PORT: Number(env.SMTP_PORT),
		SMTP_USER: env.SMTP_USER,
		SMTP_PASSWORD: env.SMTP_PASSWORD,
		SMTP_FROM: env.SMTP_FROM,

		//----------------------------------
		// Only needed for the cloud server:
		//----------------------------------

		SHOP_API_KEYS: {
			test: env.REVENUE_CAT_TEST,
			android: env.REVENUE_CAT_ANDROID,
			ios: env.REVENUE_CAT_IOS,
			macos: env.REVENUE_CAT_MACOS,
			web: env.REVENUE_CAT_WEB,
		} as const,

		REVENUE_CAT_ENTITLEMENT_CLOUD_SYNC: env.REVENUE_CAT_ENTITLEMENT_CLOUD_SYNC,
		REVENUE_CAT_ENTITLEMENT_PRO_TEAM_UNLIMITED: env.REVENUE_CAT_ENTITLEMENT_PRO_TEAM_UNLIMITED,
		REVENUE_CAT_ENTITLEMENT_PRO_TEAM_5: env.REVENUE_CAT_ENTITLEMENT_PRO_TEAM_5,
	};
}

export const {
	IS_CLOUD,
	PORT,
	DISABLE_REGISTRATIONS,
	USE_SQLITE_WAL,
	TRUST_PROXY,
	SMTP_HOST,
	SMTP_PORT,
	SMTP_USER,
	SMTP_PASSWORD,
	SMTP_FROM,
	SHOP_API_KEYS,
	REVENUE_CAT_ENTITLEMENT_CLOUD_SYNC,
	REVENUE_CAT_ENTITLEMENT_PRO_TEAM_UNLIMITED,
	REVENUE_CAT_ENTITLEMENT_PRO_TEAM_5,
} = readEnvironment();
