import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../statistics/team_statistics.dart';
import 'sync_service_provider.dart';
import 'timeblocks_provider.dart';

typedef TeamStatisticsQuery = ({DateTime from, DateTime to});

/// All team recordings, including those of other members if the user may read them
final teamRecordingsProvider = StreamProvider<List<Recording>>((ref) {
  final db = ref.watch(AppDatabase.provider);
  return db.recordingDao.watchTeamRecordings();
});

/// [TeamStatistics] of the range of a [TeamStatisticsQuery].
/// Not kept while unused, as the statistics only include the time until they were computed.
final teamStatisticsProvider = Provider.autoDispose.family<AsyncValue<TeamStatistics>, TeamStatisticsQuery>((ref, query) {
  final recordings = ref.watch(teamRecordingsProvider);
  final timeblocks = ref.watch(allTimeblocksProvider);
  final syncState = ref.watch(syncStateProvider);
  for (final value in [recordings, timeblocks, syncState]) {
    if (value.hasError) return AsyncError(value.error!, value.stackTrace ?? StackTrace.current);
  }
  if (!recordings.hasValue || !timeblocks.hasValue || !syncState.hasValue) return const AsyncLoading();
  return AsyncData(TeamStatistics.compute(
    recordings: recordings.requireValue,
    timeblocks: timeblocks.requireValue,
    // Teams need a sync account, so the user id is known
    ownUserId: syncState.requireValue?.userId ?? 0,
    from: query.from,
    to: query.to,
  ));
});
