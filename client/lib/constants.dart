const recurrenceDaily = 'DAILY';
const recurrenceWeekly = 'WEEKLY';
const recurrenceMonthly = 'MONTHLY';
const recurrenceNone = 'none';

/// The weekdays as stored in Timeblock.weekdays (iCalendar BYDAY values), starting with [DateTime.monday]
const weekdayCodes = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

const paymentTypeHourly = 'HOURLY';
const paymentTypePerTask = 'PER_TASK';
const paymentTypeNone = 'none';

const weekLength = 7;
const sourceCodeUrl = 'https://github.com/JodliDev/TimeSquirrel';
const reportIssueUrl = '$sourceCodeUrl/issues/new';
const settingsKey = String.fromEnvironment('SETTINGS_KEY');
const cloudUrl = String.fromEnvironment('CLOUD_URL');
const revenueCatApiTest = String.fromEnvironment('REVENUE_CAT_API_TEST');
const revenueCatApiAndroid = String.fromEnvironment('REVENUE_CAT_API_ANDROID');
const revenueCatApiIos = String.fromEnvironment('REVENUE_CAT_API_IOS');
const revenueCatApiMacOS = String.fromEnvironment('REVENUE_CAT_API_MACOS');
const revenueCatApiWeb = String.fromEnvironment('REVENUE_CAT_API_WEB');

const revenueCatWebLinkProDevice = String.fromEnvironment('REVENUE_CAT_WEB_LINK_PRO_DEVICE');
const revenueCatWebLinkProSync = String.fromEnvironment('REVENUE_CAT_WEB_LINK_PRO_SYNC');
const revenueCatWebLinkCloudSync = String.fromEnvironment('REVENUE_CAT_WEB_LINK_CLOUD_SYNC');
const revenueCatWebLinkProTeam5 = String.fromEnvironment('REVENUE_CAT_WEB_LINK_PRO_TEAM_5');
const revenueCatWebLinkProTeamUnlimited = String.fromEnvironment('REVENUE_CAT_WEB_LINK_PRO_TEAM_UNLIMITED');
const revenueCatOfferingProDevice = String.fromEnvironment('REVENUE_CAT_OFFERING_PRO_DEVICE');
const revenueCatOfferingProSync = String.fromEnvironment('REVENUE_CAT_OFFERING_PRO_SYNC');
const revenueCatOfferingCloudSync = String.fromEnvironment('REVENUE_CAT_OFFERING_CLOUD_SYNC');
const revenueCatOfferingProTeam5 = String.fromEnvironment('REVENUE_CAT_OFFERING_PRO_TEAM_5');
const revenueCatOfferingProTeamUnlimited = String.fromEnvironment('REVENUE_CAT_OFFERING_PRO_TEAM_UNLIMITED');
const revenueCatEntitlementProDevice = String.fromEnvironment('REVENUE_CAT_ENTITLEMENT_PRO_DEVICE', defaultValue: 'pro_device');
const revenueCatEntitlementProSync = String.fromEnvironment('REVENUE_CAT_ENTITLEMENT_PRO_SYNC', defaultValue: 'pro_sync');
const revenueCatEntitlementCloudSync = String.fromEnvironment('REVENUE_CAT_ENTITLEMENT_CLOUD_SYNC', defaultValue: 'cloud_sync');
const revenueCatEntitlementProTeam5 = String.fromEnvironment('REVENUE_CAT_ENTITLEMENT_PRO_TEAM_5', defaultValue: 'pro_team_5');
const revenueCatEntitlementProTeamUnlimited = String.fromEnvironment('REVENUE_CAT_ENTITLEMENT_PRO_TEAM_UNLIMITED', defaultValue: 'pro_team_unlimited');