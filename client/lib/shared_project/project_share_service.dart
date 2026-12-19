import '../database/database.dart';
import '../services/server_client.dart';
import 'project_share.dart';

/// Manages the share links of the projects of the sync account (see [ProjectShare])
class ProjectShareService {
  final ServerClient server;

  const ProjectShareService(this.server);

  /// All share links of the project [projectIdHash] (see [ProjectShare])
  Future<List<ProjectShare>> loadShares(SyncState state, String projectIdHash) async {
    final response = await server.sendAuthenticated(state, '/api/share/list', {'projectIdHash': projectIdHash}) as Map;
    return [
      for (final share in response['shares'] as List<dynamic>) ProjectShare.fromJson(Map<String, dynamic>.from(share as Map)),
    ];
  }

  /// Creates a share link for the personal project [projectIdHash], which has to be uploaded already
  Future<ProjectShare> createShare(SyncState state, String projectIdHash, SharePermissions permissions, {DateTime? expires}) async {
    final response = await server.sendAuthenticated(state, '/api/share/create', {
      'projectIdHash': projectIdHash,
      'canCreate': permissions.canCreate,
      'canEdit': permissions.canEdit,
      'canDelete': permissions.canDelete,
      'expires': expires?.millisecondsSinceEpoch,
    }) as Map;
    return ProjectShare.fromJson(Map<String, dynamic>.from(response['share'] as Map));
  }

  /// Changes the permissions and the expiry date of a share link. [expires] is kept if [changeExpires] is false
  Future<ProjectShare> updateShare(
    SyncState state,
    int projectShareId, {
    SharePermissions? permissions,
    bool changeExpires = false,
    DateTime? expires,
  }) async {
    final response = await server.sendAuthenticated(state, '/api/share/update', {
      'projectShareId': projectShareId,
      if (permissions != null) ...{
        'canCreate': permissions.canCreate,
        'canEdit': permissions.canEdit,
        'canDelete': permissions.canDelete,
      },
      if (changeExpires) 'expires': expires?.millisecondsSinceEpoch,
    }) as Map;
    return ProjectShare.fromJson(Map<String, dynamic>.from(response['share'] as Map));
  }

  /// Deletes a share link, so it stops working
  Future<void> deleteShare(SyncState state, int projectShareId) async {
    await server.sendAuthenticated(state, '/api/share/delete', {'projectShareId': projectShareId});
  }
}
