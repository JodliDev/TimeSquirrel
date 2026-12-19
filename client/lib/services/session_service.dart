import '../database/database.dart';
import 'server_client.dart';

/// Credentials that give calendar apps read and write access to the timeblocks via CalDAV.
/// The username is the userId of the account.
class CalDavSession {
  final int sessionId;
  final String description;
  final String password;
  final DateTime expires;

  const CalDavSession({
    required this.sessionId,
    required this.description,
    required this.password,
    required this.expires,
  });

  factory CalDavSession.fromJson(Map<String, dynamic> json) => CalDavSession(
        sessionId: (json['sessionId'] as num).toInt(),
        description: json['description'] as String? ?? '',
        password: json['token'] as String,
        expires: DateTime.fromMillisecondsSinceEpoch((json['expires'] as num).toInt()),
      );
}

/// A device that is connected to the sync account
class DeviceSession {
  final int sessionId;
  final String description;
  final DateTime? lastSync;
  final DateTime expires;

  /// Whether this is the session of this device
  final bool isCurrent;

  const DeviceSession({
    required this.sessionId,
    required this.description,
    required this.lastSync,
    required this.expires,
    required this.isCurrent,
  });

  factory DeviceSession.fromJson(Map<String, dynamic> json) {
    final lastSync = (json['lastSync'] as num?)?.toInt();
    return DeviceSession(
      sessionId: (json['sessionId'] as num).toInt(),
      description: json['description'] as String? ?? '',
      lastSync: lastSync == null || lastSync == 0 ? null : DateTime.fromMillisecondsSinceEpoch(lastSync),
      expires: DateTime.fromMillisecondsSinceEpoch((json['expires'] as num).toInt()),
      isCurrent: json['isCurrent'] == 1,
    );
  }
}

/// The sessions of the sync account: its devices and the credentials of calendar apps (CalDAV)
class SessionService {
  final ServerClient server;

  const SessionService(this.server);

  /// The devices that are connected to the account of [state]
  Future<List<DeviceSession>> getDeviceSessions(SyncState state) async {
    final response = await server.sendAuthenticated(state, '/api/session/list') as List<dynamic>? ?? [];
    return response.map((json) => DeviceSession.fromJson(json as Map<String, dynamic>)).toList();
  }

  /// Removes the access of another device of the account
  Future<void> deleteDeviceSession(SyncState state, int sessionId) async {
    await server.sendAuthenticated(state, '/api/session/delete', {'sessionId': sessionId});
  }

  /// The CalDAV credentials of the account of [state]
  Future<List<CalDavSession>> getCalDavSessions(SyncState state) async {
    final response = await server.sendAuthenticated(state, '/api/caldavSession/list') as List<dynamic>? ?? [];
    return response.map((json) => CalDavSession.fromJson(json as Map<String, dynamic>)).toList();
  }

  /// Creates CalDAV credentials named [description]
  Future<CalDavSession> createCalDavSession(SyncState state, String description) async {
    final response = await server.sendAuthenticated(state, '/api/caldavSession/create', {'description': description});
    return CalDavSession.fromJson(response as Map<String, dynamic>);
  }

  /// Deletes CalDAV credentials, so calendar apps that use them lose access
  Future<void> deleteCalDavSession(SyncState state, int sessionId) async {
    await server.sendAuthenticated(state, '/api/caldavSession/delete', {'sessionId': sessionId});
  }
}
