import 'dart:convert';

import '../settings/settings_dao.dart';

/// Permissions of a team member (see TeamPermissions in server/src/database/tables/TeamPermission.ts).
/// Members without any permission can only change their own entries.
class TeamPermissions {
  /// Can manage the team (members, permissions, name) and change all entries of other members (implies [canWrite])
  final bool isAdmin;

  /// Can change (and delete) entries of other members, except their recordings
  final bool canWrite;

  const TeamPermissions({this.isAdmin = false, this.canWrite = false});

  factory TeamPermissions.fromJson(Map<String, dynamic> json) =>
      TeamPermissions(isAdmin: json['isAdmin'] == true, canWrite: json['canWrite'] == true);

  /// Returns null if [json] is not an object (e.g. for users that are not part of a team)
  static TeamPermissions? tryFromJson(dynamic json) => json is Map<String, dynamic> ? TeamPermissions.fromJson(json) : null;

  Map<String, dynamic> toJson() => {'isAdmin': isAdmin, 'canWrite': canWrite};

  TeamPermissions copyWith({bool? isAdmin, bool? canWrite}) =>
      TeamPermissions(isAdmin: isAdmin ?? this.isAdmin, canWrite: canWrite ?? this.canWrite);

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is TeamPermissions && isAdmin == other.isAdmin && canWrite == other.canWrite;

  @override
  int get hashCode => Object.hash(isAdmin, canWrite);
}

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

  /// Permissions of the user in its team, null if the user is not part of a team
  final TeamPermissions? permissions;

  /// Name of the user that is shown to the other team members
  final String? userLabel;

  /// Pending request to join a team (only while the user is not part of a team)
  final TeamJoinRequest? joinRequest;

  const TeamState({this.teamId, this.teamToken, this.permissions, this.userLabel, this.joinRequest});

  bool get isMember => teamId != null;
  bool get isAdmin => isMember && (permissions?.isAdmin ?? false);

  /// Whether the user can change entries of other members (recordings of others need [isAdmin])
  bool get canWrite => isAdmin || (isMember && (permissions?.canWrite ?? false));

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
          permissions == other.permissions &&
          userLabel == other.userLabel &&
          jsonEncode(joinRequest?.toJson()) == jsonEncode(other.joinRequest?.toJson());

  @override
  int get hashCode => Object.hash(teamId, teamToken, permissions, userLabel, jsonEncode(joinRequest?.toJson()));
}

/// Stores the [TeamState] in the settings table
class TeamStates {
  static const settingsKeys = [
    SettingsKey.teamId,
    SettingsKey.teamToken,
    SettingsKey.teamPermissions,
    SettingsKey.userLabel,
    SettingsKey.teamJoinRequest,
  ];

  final SettingsDao _settings;

  TeamStates(this._settings);

  Future<TeamState> getTeamState() async {
    final joinRequest = await _settings.loadString(SettingsKey.teamJoinRequest);
    final permissions = await _settings.loadString(SettingsKey.teamPermissions);
    return TeamState(
      teamId: await _settings.loadInt(SettingsKey.teamId),
      teamToken: await _settings.loadString(SettingsKey.teamToken),
      permissions: permissions == null ? null : TeamPermissions.tryFromJson(jsonDecode(permissions)),
      userLabel: await _settings.loadString(SettingsKey.userLabel),
      joinRequest: joinRequest == null ? null : TeamJoinRequest.fromJson(jsonDecode(joinRequest) as Map<String, dynamic>),
    );
  }

  /// Saves the team that the server reported. A pending join request is removed once the user is in a team.
  Future<void> saveTeam({required int? teamId, required TeamPermissions? permissions}) {
    return _settings.transaction(() async {
      await _settings.saveInt(SettingsKey.teamId, teamId);
      await savePermissions(teamId == null ? null : permissions);
      if (teamId == null) {
        await _settings.deleteKey(SettingsKey.teamToken);
      } else {
        await _settings.deleteKey(SettingsKey.teamJoinRequest);
      }
    });
  }

  Future<void> savePermissions(TeamPermissions? permissions) =>
      _settings.saveString(SettingsKey.teamPermissions, permissions == null ? null : jsonEncode(permissions.toJson()));

  Future<void> saveTeamToken(String? teamToken) => _settings.saveString(SettingsKey.teamToken, teamToken);

  Future<void> saveUserLabel(String userLabel) => _settings.saveString(SettingsKey.userLabel, userLabel);

  Future<void> saveJoinRequest(TeamJoinRequest? request) =>
      _settings.saveString(SettingsKey.teamJoinRequest, request == null ? null : jsonEncode(request.toJson()));
}
