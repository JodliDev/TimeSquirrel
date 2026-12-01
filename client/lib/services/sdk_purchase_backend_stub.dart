import '../database/settings/settings_dao.dart';
import 'purchase_service.dart';

// Replaces sdk_purchase_backend.dart in builds without purchases_flutter.
// Purchases are then made via web purchase links on all platforms (see useWebPurchases).

/// Whether purchases_flutter is part of this build
const storeSdkIncluded = false;

PurchaseBackend createSdkPurchaseBackend(String apiKey, SettingsDao settings, {required bool singleUser}) =>
    throw UnsupportedError('purchases_flutter is not part of this build');
