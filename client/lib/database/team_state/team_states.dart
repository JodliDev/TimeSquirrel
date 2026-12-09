import 'dart:convert';

import '../settings/settings_dao.dart';

/// Permissions of a team member (see TeamPermission in server/src/database/tables/TeamPermission.ts).
/// Members without a permission can only change their own entries.
const teamPermissionAdmin = 'admin';
const teamPermissionWrite = 'write';

/// A request of this user to join a team, which a team admin has to approve via [joinCode]
class TeamJoinRequest {
  final String joinSecret;
  final String joinCode;
  final DateTime date;

  const TeamJoinRequest({required this.joinSecret, required this.joinCode, required this.date});

  factory TeamJoinRequest.fromJson(Map<String, dynamic> json) => TeamJoinRequest(
        joinSecret: json['joinSecret'] as String,
        joinCode: json['joinCode'] as String,
        date: DateTime.fromMillisecondsSinceEpoch((json['date'] as num).toInt()),
      );

  Map<String, dynamic> toJson() => {'joinSecret': joinSecret, 'joinCode': joinCode, 'date': date.millisecondsSinceEpoch};
}

/// Team of the sync account, as the server reported it during the last sync
class TeamState {
  /// Null if the user is not part of a team
  final int? teamId;
  final String? teamToken;

  /// Permission of the user in its team ([teamPermissionAdmin], [teamPermissionWrite] or null)
  final String? permission;

  /// Name of the user that is shown to the other team members
  final String? userLabel;

  /// Pending request to join a team (only while the user is not part of a team)
  final TeamJoinRequest? joinRequest;

  const TeamState({this.teamId, this.teamToken, this.permission, this.userLabel, this.joinRequest});

  bool get isMember => teamId != null;
  bool get isAdmin => isMember && permission == teamPermissionAdmin;

  /// Whether the user can change entries of other members (recordings of others need [isAdmin])
  bool get canWrite => isMember && (permission == teamPermissionAdmin || permission == teamPermissionWrite);

  /// Whether the user with [ownUserId] is allowed to change an entry that was created by [userId].
  /// Must stay in sync with canEdit in server/src/auth/scope.ts
  bool canEdit({required int? ownUserId, required bool isTeam, required int? userId, bool isRecording = false}) {
    // Entries that were not synced yet have no userId
    if (!isTeam || userId == null || userId == ownUserId) {
      return true;
    }
    return isRecording ? isAdmin : canWrite;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TeamState &&
          teamId == other.teamId &&
          teamToken == other.teamToken &&
          permission == other.permission &&
          userLabel == other.userLabel &&
          jsonEncode(joinRequest?.toJson()) == jsonEncode(other.joinRequest?.toJson());

  @override
  int get hashCode => Object.hash(teamId, teamToken, permission, userLabel, jsonEncode(joinRequest?.toJson()));
}

/// Stores the [TeamState] in the settings table
class TeamStates {
  static const settingsKeys = [
    SettingsKey.teamId,
    SettingsKey.teamToken,
    SettingsKey.teamPermission,
    SettingsKey.userLabel,
    SettingsKey.teamJoinRequest,
  ];

  final SettingsDao _settings;

  TeamStates(this._settings);

  Future<TeamState> getTeamState() async {
    final joinRequest = await _settings.loadString(SettingsKey.teamJoinRequest);
    return TeamState(
      teamId: await _settings.loadInt(SettingsKey.teamId),
      teamToken: await _settings.loadString(SettingsKey.teamToken),
      permission: await _settings.loadString(SettingsKey.teamPermission),
      userLabel: await _settings.loadString(SettingsKey.userLabel),
      joinRequest: joinRequest == null ? null : TeamJoinRequest.fromJson(jsonDecode(joinRequest) as Map<String, dynamic>),
    );
  }

  /// Saves the team that the server reported. A pending join request is removed once the user is in a team.
  Future<void> saveTeam({required int? teamId, required String? permission}) {
    return _settings.transaction(() async {
      await _settings.saveInt(SettingsKey.teamId, teamId);
      await _settings.saveString(SettingsKey.teamPermission, teamId == null ? null : permission);
      if (teamId == null) {
        await _settings.deleteKey(SettingsKey.teamToken);
      } else {
        await _settings.deleteKey(SettingsKey.teamJoinRequest);
      }
    });
  }

  Future<void> savePermission(String? permission) => _settings.saveString(SettingsKey.teamPermission, permission);

  Future<void> saveTeamToken(String? teamToken) => _settings.saveString(SettingsKey.teamToken, teamToken);

  Future<void> saveUserLabel(String userLabel) => _settings.saveString(SettingsKey.userLabel, userLabel);

  Future<void> saveJoinRequest(TeamJoinRequest? request) =>
      _settings.saveString(SettingsKey.teamJoinRequest, request == null ? null : jsonEncode(request.toJson()));
}
