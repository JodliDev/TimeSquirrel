import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import 'server_services_provider.dart';
import 'sync_service_provider.dart';

/// Name and members of the team, null if the user is not part of a team.
/// The info that was saved by the last request is used first (e.g. while offline) and loaded from the server again in
/// the background. Only waits for the server if nothing was saved yet. Loaded once and kept, rebuilt whenever the team
/// state changes after a sync. Use [TeamInfoNotifier.reload] to get changes of the team from the server.
final teamInfoProvider = AsyncNotifierProvider<TeamInfoNotifier, TeamInfo?>(TeamInfoNotifier.new);

class TeamInfoNotifier extends AsyncNotifier<TeamInfo?> {
  @override
  Future<TeamInfo?> build() async {
    final syncState = await ref.watch(syncStateProvider.future);
    final teamState = await ref.watch(teamStateProvider.future);
    if (syncState == null || !teamState.isMember) return null;

    final saved = await ref.read(AppDatabase.provider).teamStates.getTeamInfo();
    if (saved == null) {
      return ref.read(teamServiceProvider).loadTeamInfo(syncState);
    }
    // The saved info is kept if the server can not be reached
    unawaited(reload().then((_) {}, onError: (_) {}));
    return saved;
  }

  /// Loads the info from the server and saves it. Throws if the request failed, the previous info is kept then.
  Future<TeamInfo?> reload() async {
    final syncState = await ref.read(syncStateProvider.future);
    final teamState = await ref.read(teamStateProvider.future);
    if (syncState == null || !teamState.isMember) return null;

    final info = await ref.read(teamServiceProvider).loadTeamInfo(syncState);
    if (ref.mounted) {
      state = AsyncData(info);
    }
    return info;
  }
}
