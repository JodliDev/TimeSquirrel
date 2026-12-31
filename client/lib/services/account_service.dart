import '../database/database.dart';
import '../methods.dart';
import 'device_name.dart' as device_name;
import 'purchase_id_service.dart';
import 'server_client.dart';
import 'web_service.dart';

/// Credentials of an account and the payment state that the server reported for it
typedef SyncCredentials = ({int userId, String token, CloudPaymentState payment});
typedef JoinRequest = ({String joinSecret, String joinCode});

/// The sync account of this device: creating or joining one, connecting other devices and disconnecting
class AccountService {
  final AppDatabase db;
  final ServerClient server;

  /// Removes the app user ids of the previous account when the account changes
  final PurchaseIdService purchaseIds;

  /// The default for the name of this device (see [loadDeviceName])
  final Future<String> Function() getDeviceName;

  AccountService({
    required this.db,
    required this.server,
    required this.purchaseIds,
    this.getDeviceName = device_name.getDeviceName,
  });

  /// Name of this device that is shown to the user on other devices: the one chosen by the user, otherwise the default
  Future<String> loadDeviceName() async =>
      await db.settingsDao.loadString(SettingsKey.syncDeviceName) ?? await getDeviceName();

  /// Saves the [name] of this device that is used for new sessions. An empty [name] restores the default.
  Future<void> saveDeviceName(String name) async {
    final trimmed = name.trim();
    final isDefault = trimmed.isEmpty || trimmed == await getDeviceName();
    await db.settingsDao.saveString(SettingsKey.syncDeviceName, isDefault ? null : trimmed);
  }

  /// Extracts the credentials of a login like response
  SyncCredentials _parseCredentials(dynamic response) {
    if (response is Map) {
      final userId = (response['userId'] as num?)?.toInt();
      final token = response['token'] as String?;
      // Self hosted servers do not send a payment state, the cloud server sends 0 if there is no demo period
      final demoExpiresDate = (response['demoExpiresDate'] as num?)?.toInt() ?? 0;
      db.settingsDao.saveString(SettingsKey.userLabel, response['userLabel']);
      final payment = CloudPaymentState(
        demoExpiresDate: demoExpiresDate == 0 ? null : DateTime.fromMillisecondsSinceEpoch(demoExpiresDate),
      );
      if (userId != null && token != null) {
        return (userId: userId, token: token, payment: payment);
      }
    }
    throw Exception(getAppLocalizations().unknownError);
  }

  /// Saves [credentials] as new, enabled sync state. Previously synced data is synced again with the new account.
  Future<void> saveCredentials(SyncCredentials credentials, {String? url, bool cloudSync = false}) async {
    // The purchase ids of the new account are loaded with the next sync
    await purchaseIds.removeBorrowedPurchaseIds(includingUser: true);
    await db.syncStates.saveConnection(
      url: url == null ? null : cleanServerUrl(url),
      cloudSync: cloudSync,
      userId: credentials.userId,
      token: credentials.token,
    );
    if (cloudSync) {
      await db.syncStates.saveCloudPaymentState(credentials.payment);
    }
  }

  /// Removes the credentials of this device and its session on the server. No synced data is deleted.
  /// A scheduled sync has to be cancelled before (see [SyncService.cancelScheduledSync]).
  /// Returns false if the session could not be deleted on the server (e.g. because it was not reachable).
  /// The credentials are removed in any case.
  Future<bool> disconnect() async {
    final state = await db.syncStates.getSyncState();
    var sessionDeleted = true;
    if (state != null && state.hasCredentials) {
      try {
        await server.sendAuthenticated(state, '/api/session/deleteCurrent');
      } on ServerException {
        // The server only refuses if the session is invalid already
      } catch (_) {
        sessionDeleted = false;
      }
    }
    await db.syncStates.clearCredentials();
    await purchaseIds.removeBorrowedPurchaseIds(includingUser: true);
    return sessionDeleted;
  }

  /// Sends the optional [email] of the account of [state] to the server and stores it locally.
  /// An empty [email] removes the stored address.
  Future<void> saveEmail(SyncState state, String email) async {
    final trimmedEmail = email.trim();
    await server.sendAuthenticated(state, '/api/user/saveSyncEmail', {'email': trimmedEmail});
    await db.syncStates.saveEmail(trimmedEmail);
  }

  /// Creates a new user on the server of [baseUrl]
  Future<SyncCredentials> createUser(String baseUrl) async {
    final response = await server.send(baseUrl, '/api/user/createUser', {
      'description': await loadDeviceName(),
    });
    return _parseCredentials(response);
  }

  // Joining the user of another device. The new device requests to join, the existing device searches for the join code
  // and approves the request, then the new device accepts the approved request.

  /// Requests to join a user on the server of [baseUrl]. The join code has to be entered on the existing device.
  Future<JoinRequest> requestJoin(String baseUrl) async {
    final response = await server.send(baseUrl, '/api/join/request', {
      'newDescription': await loadDeviceName(),
    }) as Map;
    return (joinSecret: response['joinSecret'] as String, joinCode: response['joinCode'] as String);
  }

  /// Returns the description of the existing device once it approved the request of [joinSecret], null before that
  Future<String?> getJoinStatus(String baseUrl, String joinSecret) async {
    final response = await server.send(baseUrl, '/api/join/status', {'joinSecret': joinSecret}) as Map;
    return response['approved'] == true ? response['existingDescription'] as String? ?? '' : null;
  }

  /// Accepts the approved request of [joinSecret] and returns the credentials of the user of the existing device
  Future<SyncCredentials> acceptJoin(String baseUrl, String joinSecret) async {
    final response = await server.send(baseUrl, '/api/join/accept', {'joinSecret': joinSecret});
    return _parseCredentials(response);
  }

  /// Requests to join the user with [email] on the server of [baseUrl]. The server sends the join code to [email],
  /// which has to be passed to [approveJoinByEmail] together with the returned join secret.
  Future<String> requestJoinByEmail(String baseUrl, String email) async {
    final response = await server.send(baseUrl, '/api/join/requestEmail', {
      'email': email.trim(),
      'newDescription': await loadDeviceName(),
    }) as Map;
    return response['joinSecret'] as String;
  }

  /// Returns the credentials of the user if [joinCode] is the code that was sent via email for [joinSecret]
  Future<SyncCredentials> approveJoinByEmail(String baseUrl, String joinSecret, String joinCode) async {
    final response = await server.send(baseUrl, '/api/join/approveEmail', {
      'joinSecret': joinSecret,
      'joinCode': joinCode,
    });
    return _parseCredentials(response);
  }

  Future<void> rejectJoin(String baseUrl, String joinSecret) async {
    await server.send(baseUrl, '/api/join/reject', {'joinSecret': joinSecret});
  }

  /// Claims the join request of [joinCode] for the user of [state] and returns the description of the new device
  Future<String> searchDevice(SyncState state, String joinCode) async {
    final response = await server.sendAuthenticated(state, '/api/join/search', {'joinCode': joinCode}) as Map;
    return response['newDescription'] as String? ?? '';
  }

  /// Approves the join request of [joinCode] that was claimed by [searchDevice]
  Future<void> approveDevice(SyncState state, String joinCode) async {
    await server.sendAuthenticated(state, '/api/join/approve', {
      'joinCode': joinCode,
      'existingDescription': await loadDeviceName(),
    });
  }
}
