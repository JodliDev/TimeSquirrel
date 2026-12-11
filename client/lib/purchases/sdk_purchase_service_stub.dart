import 'package:time_squirrel_client/purchases/purchase_values.dart';
import 'package:time_squirrel_client/services/purchase_service.dart';

import '../database/settings/settings_dao.dart';

// Replaces sdk_purchase_backend.dart in builds without purchases_flutter.
// Purchases are then made via web purchase links on all platforms (see useWebPurchases).

/// Whether purchases_flutter is part of this build
const storeSdkIncluded = false;

PurchaseService createSdkPurchaseService(SettingsDao settings, AccountAppUserIds accountAppUserIds, bool hasStore) =>
    throw UnsupportedError('purchases_flutter is not part of this build');
