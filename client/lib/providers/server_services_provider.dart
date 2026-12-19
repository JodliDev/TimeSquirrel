import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../services/account_service.dart';
import '../services/device_name.dart' as device_name;
import '../services/purchase_id_service.dart';
import '../services/server_client.dart';
import '../services/session_service.dart';
import '../services/team_service.dart';
import '../shared_project/project_share_service.dart';
import 'pro_provider.dart';

/// Sends the requests of all services to the server
final serverClientProvider = Provider<ServerClient>((ref) => ServerClient());

/// Reads the name of this device that is shown to the user on other devices
final deviceNameProvider = Provider<Future<String> Function()>((ref) => device_name.getDeviceName);

final purchaseIdServiceProvider = Provider<PurchaseIdService>((ref) => PurchaseIdService(
      db: ref.watch(AppDatabase.provider),
      server: ref.watch(serverClientProvider),
      purchaseService: ref.watch(purchaseServiceProvider),
      onPurchaseIdsChanged: () => ref.invalidate(proBoughtStatusProvider),
    ));

final accountServiceProvider = Provider<AccountService>((ref) => AccountService(
      db: ref.watch(AppDatabase.provider),
      server: ref.watch(serverClientProvider),
      purchaseIds: ref.watch(purchaseIdServiceProvider),
      getDeviceName: ref.watch(deviceNameProvider),
    ));

final projectShareServiceProvider = Provider<ProjectShareService>((ref) => ProjectShareService(ref.watch(serverClientProvider)));

final teamServiceProvider = Provider<TeamService>(
    (ref) => TeamService(db: ref.watch(AppDatabase.provider), server: ref.watch(serverClientProvider)));

final sessionServiceProvider = Provider<SessionService>((ref) => SessionService(ref.watch(serverClientProvider)));
