const useWal = process.env.USE_SQLITE_WAL?.trim().toLowerCase();
const isCloud = process.env.IS_CLOUD?.trim().toLowerCase();

export const IS_CLOUD = !!isCloud && isCloud !== "false" && isCloud !== "0";
export const PORT = process.env.PORT ?? 20919;
export const USE_SQLITE_WAL = !!useWal && useWal !== "false" && useWal !== "0";
export const SMTP_HOST = process.env.SMTP_HOST;
export const SMTP_PORT = Number(process.env.SMTP_PORT);
export const SMTP_USER = process.env.SMTP_USER;
export const SMTP_PASSWORD = process.env.SMTP_PASSWORD;
export const SMTP_FROM = process.env.SMTP_FROM;

//----------------------------------
// Only needed for the cloud server:
//----------------------------------

export const SHOP_API_KEYS = {
	test: process.env.REVENUE_CAT_TEST,
	android: process.env.REVENUE_CAT_ANDROID,
	ios: process.env.REVENUE_CAT_IOS,
	macos: process.env.REVENUE_CAT_MACOS,
	web: process.env.REVENUE_CAT_WEB,
} as const;

export const REVENUE_CAT_ENTITLEMENT_CLOUD_SYNC = process.env.REVENUE_CAT_ENTITLEMENT_CLOUD_SYNC;