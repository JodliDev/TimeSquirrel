import 'package:clock/clock.dart';
import 'dart:convert';

import '../settings/settings_dao.dart';

/// Names of the synced tables, as used by the server (see tablesToSync)
const projectsTable = 'projects';
const timeblocksTable = 'timeblocks';
const recordingsTable = 'recordings';
const tasksTable = 'tasks';

/// Permissions of a team member (see TeamPermissions in server/src/database/tables/TeamPermission.ts).
/// Members can always change their own entries. Team projects are always visible to all members.
class TeamPermissions {
  /// Can manage the team (members, permissions, name) and has all other permissions
  final bool isAdmin;

  /// Receives the tasks of other members
  final bool readTasks;

  /// Can change (and delete) tasks of other members (implies [readTasks])
  final bool writeTasks;
  final bool createTasks;

  /// Receives the timeblocks of other members
  final bool readTimeblocks;

  /// Can change (and delete) timeblocks of other members (implies [readTimeblocks])
  final bool writeTimeblocks;
  final bool createTimeblocks;

  /// Receives the recordings of other members (which only admins can change)
  final bool readRecordings;

  /// Can create team recordings
  final bool createRecordings;

  /// Can change (and delete) projects of other members (deleting a project deletes all its entries)
  final bool writeProjects;
  final bool createProjects;

  const TeamPermissions({
    this.isAdmin = false,
    this.readTasks = false,
    this.writeTasks = false,
    this.createTasks = false,
    this.readTimeblocks = false,
    this.writeTimeblocks = false,
    this.createTimeblocks = false,
    this.readRecordings = false,
    this.createRecordings = false,
    this.writeProjects = false,
    this.createProjects = false,
  });

  factory TeamPermissions.fromJson(Map<String, dynamic> json) => TeamPermissions(
        isAdmin: json['isAdmin'] == true,
        readTasks: json['readTasks'] == true,
        writeTasks: json['writeTasks'] == true,
        createTasks: json['createTasks'] == true,
        readTimeblocks: json['readTimeblocks'] == true,
        writeTimeblocks: json['writeTimeblocks'] == true,
        createTimeblocks: json['createTimeblocks'] == true,
        readRecordings: json['readRecordings'] == true,
        createRecordings: json['createRecordings'] == true,
        writeProjects: json['writeProjects'] == true,
        createProjects: json['createProjects'] == true,
      );

  /// Returns null if [json] is not an object (e.g. for users that are not part of a team)
  static TeamPermissions? tryFromJson(dynamic json) => json is Map<String, dynamic> ? TeamPermissions.fromJson(json) : null;

  Map<String, dynamic> toJson() => {
        'isAdmin': isAdmin,
        'readTasks': readTasks,
        'writeTasks': writeTasks,
        'createTasks': createTasks,
        'readTimeblocks': readTimeblocks,
        'writeTimeblocks': writeTimeblocks,
        'createTimeblocks': createTimeblocks,
        'readRecordings': readRecordings,
        'createRecordings': createRecordings,
        'writeProjects': writeProjects,
        'createProjects': createProjects,
      };

  /// Whether entries of other members in [table] are received. Must stay in sync with canReadTeam in server/src/auth/scope.ts
  bool canRead(String table) => switch (table) {
        projectsTable => true,
        tasksTable => isAdmin || readTasks || writeTasks,
        timeblocksTable => isAdmin || readTimeblocks || writeTimeblocks,
        recordingsTable => isAdmin || readRecordings,
        _ => false,
      };

  /// Whether team entries can be created in [table] (or own entries moved into the team).
  /// Must stay in sync with canCreateTeam in server/src/auth/scope.ts
  bool canCreate(String table) => switch (table) {
        projectsTable => isAdmin || createProjects,
        tasksTable => isAdmin || createTasks,
        timeblocksTable => isAdmin || createTimeblocks,
        recordingsTable => isAdmin || createRecordings,
        _ => false,
      };

  /// Whether team entries of other members in [table] can be changed and deleted.
  /// Must stay in sync with canWriteTeam in server/src/auth/scope.ts
  bool canWriteOthers(String table) => switch (table) {
        projectsTable => isAdmin || writeProjects,
        tasksTable => isAdmin || writeTasks,
        timeblocksTable => isAdmin || writeTimeblocks,
        recordingsTable => isAdmin,
        _ => false,
      };

  @override
  bool operator ==(Object other) => other is TeamPermissions && jsonEncode(toJson()) == jsonEncode(other.toJson());

  @override
  int get hashCode => jsonEncode(toJson()).hashCode;
}

/// A request of this user to join a team, which a team admin has to approve via [joinCode]
class TeamJoinRequest {
  final String joinSecret;
  final String joinCode;
  final DateTime date;

  /// How long the server keeps a team request (TEAM_JOIN_REQUEST_LIFETIME_MS of the server)
  static const lifetime = Duration(days: 7);

  const TeamJoinRequest({required this.joinSecret, required this.joinCode, required this.date});

  /// Whether the server removed the request already because nobody approved it in time
  bool get isExpired => clock.now().isAfter(date.add(lifetime));

  factory TeamJoinRequest.fromJson(Map<String, dynamic> json) => TeamJoinRequest(
        joinSecret: json['joinSecret'] as String,
        joinCode: json['joinCode'] as String,
        date: DateTime.fromMillisecondsSinceEpoch((json['date'] as num).toInt()),
      );

  Map<String, dynamic> toJson() => {'joinSecret': joinSecret, 'joinCode': joinCode, 'date': date.millisecondsSinceEpoch};
}

/// A member of the team of the user
class TeamMember {
  final int userId;
  final String userLabel;

  /// Permissions of the member. Only known to admins
  final TeamPermissions? permissions;

  const TeamMember({required this.userId, required this.userLabel, this.permissions});

  factory TeamMember.fromJson(Map<String, dynamic> json) => TeamMember(
        userId: (json['userId'] as num).toInt(),
        userLabel: json['userLabel'] as String? ?? '',
        permissions: TeamPermissions.tryFromJson(json['permissions']),
      );

  Map<String, dynamic> toJson() => {
        'userId': userId,
        'userLabel': userLabel,
        if (permissions != null) 'permissions': permissions!.toJson(),
      };
}

/// Name and members of the team, as returned by team/getInfo of the server
class TeamInfo {
  final String teamLabel;
  final List<TeamMember> members;

  /// Most members that the team subscription allows (e.g. 5 for pro_team_5), null if it is not limited or if there is
  /// no team subscription. Only reported by the cloud server
  final int? memberLimit;

  const TeamInfo({required this.teamLabel, required this.members, this.memberLimit});

  /// Whether no more members can join because of [memberLimit]
  bool get isFull => memberLimit != null && members.length >= memberLimit!;

  /// Same format as the response of team/getInfo
  factory TeamInfo.fromJson(Map<String, dynamic> json) => TeamInfo(
        teamLabel: json['teamLabel'] as String? ?? '',
        members: (json['users'] as List<dynamic>? ?? [])
            .map((member) => TeamMember.fromJson(member as Map<String, dynamic>))
            .toList(),
        memberLimit: json['memberLimit'] as int?,
      );

  Map<String, dynamic> toJson() => {
        'teamLabel': teamLabel,
        'users': members.map((member) => member.toJson()).toList(),
        'memberLimit': memberLimit,
      };
}

/// Team of the sync account, as the server reported it during the last sync
class TeamState {
  /// Null if the user is not part of a team
  final int? teamId;

  /// Permissions of the user in its team, null if the user is not part of a team
  final TeamPermissions? permissions;

  /// Name of the user that is shown to the other team members
  final String? userLabel;

  /// Pending request to join a team (only while the user is not part of a team)
  final TeamJoinRequest? joinRequest;

  const TeamState({this.teamId, this.permissions, this.userLabel, this.joinRequest});

  bool get isMember => teamId != null;
  bool get isAdmin => isMember && (permissions?.isAdmin ?? false);

  /// Permissions in the team, no permissions if the user is not part of a team
  TeamPermissions get _permissions => isMember ? permissions ?? const TeamPermissions() : const TeamPermissions();

  /// Whether team entries can be created in [table] (see [TeamPermissions.canCreate])
  bool canCreate(String table) => _permissions.canCreate(table);

  /// Whether entries of other members in [table] are received (see [TeamPermissions.canRead])
  bool canRead(String table) => _permissions.canRead(table);

  /// Whether the team statistics are shown: they need the recordings and timeblocks of all members
  bool get canViewTeamStatistics => canRead(recordingsTable) && canRead(timeblocksTable);

  /// Whether the user with [ownUserId] is allowed to change an entry of [table] that was created by [userId].
  /// Must stay in sync with canEdit in server/src/auth/scope.ts
  bool canEdit({required int? ownUserId, required String table, required bool isTeam, required int? userId}) {
    // Entries that were not synced yet have no userId
    if (!isTeam || userId == null || userId == ownUserId) {
      return true;
    }
    return _permissions.canWriteOthers(table);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TeamState &&
          teamId == other.teamId &&
          permissions == other.permissions &&
          userLabel == other.userLabel &&
          jsonEncode(joinRequest?.toJson()) == jsonEncode(other.joinRequest?.toJson());

  @override
  int get hashCode => Object.hash(teamId, permissions, userLabel, jsonEncode(joinRequest?.toJson()));
}

/// Stores the [TeamState] in the settings table
class TeamStates {
  static const settingsKeys = [
    SettingsKey.teamId,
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
      permissions: permissions == null ? null : TeamPermissions.tryFromJson(jsonDecode(permissions)),
      userLabel: await _settings.loadString(SettingsKey.userLabel),
      joinRequest: joinRequest == null ? null : TeamJoinRequest.fromJson(jsonDecode(joinRequest) as Map<String, dynamic>),
    );
  }

  /// Saves the team that the server reported. A pending join request is removed once the user is in a team.
  /// The [TeamInfo] of the previous team is removed.
  Future<void> saveTeam({required int? teamId, required TeamPermissions? permissions}) {
    return _settings.transaction(() async {
      await _settings.saveInt(SettingsKey.teamId, teamId);
      await savePermissions(teamId == null ? null : permissions);
      await saveTeamInfo(null);
      if (teamId != null) {
        await _settings.deleteKey(SettingsKey.teamJoinRequest);
      }
    });
  }

  Future<void> savePermissions(TeamPermissions? permissions) =>
      _settings.saveString(SettingsKey.teamPermissions, permissions == null ? null : jsonEncode(permissions.toJson()));

  Future<void> saveUserLabel(String userLabel) => _settings.saveString(SettingsKey.userLabel, userLabel);

  Future<void> saveJoinRequest(TeamJoinRequest? request) =>
      _settings.saveString(SettingsKey.teamJoinRequest, request == null ? null : jsonEncode(request.toJson()));

  /// The [TeamInfo] that was last loaded from the server, null if it was never loaded for the current team
  Future<TeamInfo?> getTeamInfo() async {
    final info = await _settings.loadString(SettingsKey.teamInfo);
    if (info == null) return null;
    try {
      return TeamInfo.fromJson(jsonDecode(info) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveTeamInfo(TeamInfo? info) =>
      _settings.saveString(SettingsKey.teamInfo, info == null ? null : jsonEncode(info.toJson()));
}
