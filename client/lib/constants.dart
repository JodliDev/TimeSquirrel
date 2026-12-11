const recurrenceDaily = 'DAILY';
const recurrenceWeekly = 'WEEKLY';
const recurrenceMonthly = 'MONTHLY';
const recurrenceNone = 'none';

const paymentTypeHourly = 'HOURLY';
const paymentTypePerTask = 'PER_TASK';
const paymentTypeNone = 'none';

/// Prefixes of the app user ids that are bound to an account. Must match APP_USER_ID_TYPE_SYNC and
/// APP_USER_ID_TYPE_TEAM in server/src/payment.service.ts
const appUserIdTypeSync = 'Sync';
const appUserIdTypeTeam = 'Team';
const weekLength = 7;
const sourceCodeUrl = 'https://github.com/JodliDev/TimeSquirrel';
const hmacKey = String.fromEnvironment('HMAC_KEY');
const cloudUrl = String.fromEnvironment('CLOUD_URL');
const revenueCatApiTest = String.fromEnvironment('REVENUE_CAT_API_TEST');
const revenueCatApiAndroid = String.fromEnvironment('REVENUE_CAT_API_ANDROID');
const revenueCatApiIos = String.fromEnvironment('REVENUE_CAT_API_IOS');
const revenueCatApiMacOS = String.fromEnvironment('REVENUE_CAT_API_MACOS');
const revenueCatApiWeb = String.fromEnvironment('REVENUE_CAT_API_WEB');

const revenueCatWebLinkProDevice = String.fromEnvironment('REVENUE_CAT_WEB_LINK_PRO_DEVICE');
const revenueCatWebLinkProSync = String.fromEnvironment('REVENUE_CAT_WEB_LINK_PRO_SYNC');
const revenueCatWebLinkCloudSync = String.fromEnvironment('REVENUE_CAT_WEB_LINK_CLOUD_SYNC');
const revenueCatWebLinkTeam = String.fromEnvironment('REVENUE_CAT_WEB_LINK_TEAM');
const revenueCatOfferingProDevice = String.fromEnvironment('REVENUE_CAT_OFFERING_PRO_DEVICE');
const revenueCatOfferingProSync = String.fromEnvironment('REVENUE_CAT_OFFERING_PRO_SYNC');
const revenueCatOfferingCloudSync = String.fromEnvironment('REVENUE_CAT_OFFERING_CLOUD_SYNC');
const revenueCatOfferingProTeam = String.fromEnvironment('REVENUE_CAT_OFFERING_PRO_TEAM');
const revenueCatEntitlementProDevice = String.fromEnvironment('REVENUE_CAT_ENTITLEMENT_PRO_DEVICE', defaultValue: 'pro_device');
const revenueCatEntitlementProSync = String.fromEnvironment('REVENUE_CAT_ENTITLEMENT_PRO_SYNC', defaultValue: 'pro_sync');
const revenueCatEntitlementCloudSync = String.fromEnvironment('REVENUE_CAT_ENTITLEMENT_CLOUD_SYNC', defaultValue: 'cloud_sync');
const revenueCatEntitlementProTeam = String.fromEnvironment('REVENUE_CAT_ENTITLEMENT_PRO_TEAM', defaultValue: 'pro_team');