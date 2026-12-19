import 'package:clock/clock.dart';

import '../database/database.dart';
import 'server_client.dart';

/// Teams. A user requests to join a team, an admin of the team searches for the join code and approves the request,
/// which adds the user to the team. The team entries are loaded by the next sync (see [SyncService]).
class TeamService {
  final AppDatabase db;
  final ServerClient server;

  const TeamService({required this.db, required this.server});

  /// Saves the name of the user that is shown to the other team members
  Future<void> saveUserLabel(SyncState state, String userLabel) async {
    final trimmed = userLabel.trim();
    await server.sendAuthenticated(state, '/api/user/setUserLabel', {'userLabel': trimmed});
    await db.teamStates.saveUserLabel(trimmed);
  }

  /// Requests to join a team. The returned join code has to be entered by an admin of the team
  Future<TeamJoinRequest> requestTeam(SyncState state) async {
    final response = await server.sendAuthenticated(state, '/api/team/request') as Map;
    final request = TeamJoinRequest(
      joinSecret: response['joinSecret'] as String,
      joinCode: response['joinCode'] as String,
      date: clock.now(),
    );
    await db.teamStates.saveJoinRequest(request);
    return request;
  }

  /// Removes the join request of this user (from the server and locally)
  Future<void> cancelTeamRequest(SyncState state, TeamJoinRequest request) async {
    await server.sendAuthenticated(state, '/api/team/cancel', {'joinSecret': request.joinSecret});
    await db.teamStates.saveJoinRequest(null);
  }

  /// Creates a team with this user as admin. The team is set up by the next sync
  Future<void> createTeam(SyncState state, String teamLabel) async {
    await server.sendAuthenticated(state, '/api/team/createTeam', {'teamLabel': teamLabel.trim()});
  }

  /// Leaves the team. The team projects are deleted by the next sync (see [SyncService])
  Future<void> leaveTeam(SyncState state) async {
    await server.sendAuthenticated(state, '/api/team/leaveTeam');
  }

  /// Loads the name and members of the team from the server and saves them (see [TeamStates.getTeamInfo])
  Future<TeamInfo> loadTeamInfo(SyncState state) async {
    final response = await server.sendAuthenticated(state, '/api/team/getInfo') as Map;
    final info = TeamInfo.fromJson(Map<String, dynamic>.from(response));
    await db.teamStates.saveTeamInfo(info);
    return info;
  }

  Future<void> setTeamLabel(SyncState state, String teamLabel) async {
    await server.sendAuthenticated(state, '/api/team/setLabel', {'teamLabel': teamLabel.trim()});
  }

  /// Claims the team request of [joinCode] and returns the name of the requesting user (admins only)
  Future<String> searchTeamRequest(SyncState state, String joinCode) async {
    final response = await server.sendAuthenticated(state, '/api/team/search', {'joinCode': joinCode}) as Map;
    return response['newDescription'] as String? ?? '';
  }

  /// Approves the team request of [joinCode] that was claimed by [searchTeamRequest]
  Future<void> approveTeamRequest(SyncState state, String joinCode) async {
    await server.sendAuthenticated(state, '/api/team/approve', {'joinCode': joinCode});
  }

  /// Sets all [permissions] of the member [targetUserId]. The own permissions are applied by the next sync
  Future<void> setTeamPermissions(SyncState state, int targetUserId, TeamPermissions permissions) async {
    await server.sendAuthenticated(state, '/api/team/setPermission', {
      'targetUserId': targetUserId,
      'permissions': permissions.toJson(),
    });
  }

  Future<void> removeTeamMember(SyncState state, int targetUserId) async {
    await server.sendAuthenticated(state, '/api/team/removeUser', {'targetUserId': targetUserId});
  }
}
