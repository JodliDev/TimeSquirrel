import '../database/database.dart';
import '../services/server_client.dart';
import 'share.dart';

/// Manages the share links of the projects and tasks of the sync account (see [Share])
class ShareService {
  final ServerClient server;

  const ShareService(this.server);

  /// All share links of type [shareType] of the entry [entryIdHash] (see [Share])
  Future<List<Share>> loadShares(SyncState state, ShareType shareType, String entryIdHash) async {
    final response = await server.sendAuthenticated(state, '/api/share/list', {
      'shareType': shareType.name,
      'entryIdHash': entryIdHash,
    }) as Map;
    return [
      for (final share in response['shares'] as List<dynamic>) Share.fromJson(Map<String, dynamic>.from(share as Map)),
    ];
  }

  /// Creates a share link of type [shareType] for the personal entry [entryIdHash], which has to be uploaded already.
  /// Links of tasks can neither create tasks nor delete their task (the server ignores [SharePermissions.canCreate] and
  /// [SharePermissions.canDelete] for them)
  Future<Share> createShare(
    SyncState state,
    ShareType shareType,
    String entryIdHash,
    SharePermissions permissions, {
    DateTime? expires,
  }) async {
    final response = await server.sendAuthenticated(state, '/api/share/create', {
      'shareType': shareType.name,
      'entryIdHash': entryIdHash,
      'canCreate': permissions.canCreate,
      'canEdit': permissions.canEdit,
      'canDelete': permissions.canDelete,
      'expires': expires?.millisecondsSinceEpoch,
    }) as Map;
    return Share.fromJson(Map<String, dynamic>.from(response['share'] as Map));
  }

  /// Changes the permissions and the expiry date of a share link. [expires] is kept if [changeExpires] is false
  Future<Share> updateShare(
    SyncState state,
    int shareId, {
    SharePermissions? permissions,
    bool changeExpires = false,
    DateTime? expires,
  }) async {
    final response = await server.sendAuthenticated(state, '/api/share/update', {
      'shareId': shareId,
      if (permissions != null) ...{
        'canCreate': permissions.canCreate,
        'canEdit': permissions.canEdit,
        'canDelete': permissions.canDelete,
      },
      if (changeExpires) 'expires': expires?.millisecondsSinceEpoch,
    }) as Map;
    return Share.fromJson(Map<String, dynamic>.from(response['share'] as Map));
  }

  /// Deletes a share link, so it stops working
  Future<void> deleteShare(SyncState state, int shareId) async {
    await server.sendAuthenticated(state, '/api/share/delete', {'shareId': shareId});
  }
}
