import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../methods.dart';
import '../statistics/statistics.dart';
import 'recordings_provider.dart';
import 'timeblocks_provider.dart';

typedef StatisticsQuery = ({DateTime from, DateTime to, String? projectHashId});

/// Combines all recordings and timeblocks into [Statistics] for the range and project of a [StatisticsQuery].
/// Not kept while unused, as the statistics only include the time until they were computed.
final statisticsProvider = Provider.autoDispose.family<AsyncValue<Statistics>, StatisticsQuery>((ref, query) {
  final recordings = ref.watch(ownRecordingsProvider);
  final timeblocks = ref.watch(allTimeblocksProvider);
  return _combine(recordings, timeblocks, (recordings, timeblocks) => Statistics.compute(
    recordings: recordings,
    timeblocks: timeblocks,
    from: query.from,
    to: query.to,
    projectHashId: query.projectHashId,
  ));
});

/// Recorded times of all projects from the first recording until today. Planned times are not included.
final allTimeStatisticsProvider = Provider<AsyncValue<Statistics>>((ref) {
  final recordings = ref.watch(ownRecordingsProvider);
  return _combine(recordings, const AsyncData(<Timeblock>[]), (recordings, _) {
    final today = normalizeDate(clock.now());
    final first = recordings.fold(today, (first, r) => r.date.isBefore(first) ? normalizeDate(r.date) : first);
    return Statistics.compute(recordings: recordings, timeblocks: const [], from: first, to: addDays(today, 1));
  });
});

AsyncValue<Statistics> _combine(
  AsyncValue<List<Recording>> recordings,
  AsyncValue<List<Timeblock>> timeblocks,
  Statistics Function(List<Recording> recordings, List<Timeblock> timeblocks) compute,
) {
  for (final value in [recordings, timeblocks]) {
    if (value.hasError) return AsyncError(value.error!, value.stackTrace ?? StackTrace.current);
  }
  if (!recordings.hasValue || !timeblocks.hasValue) return const AsyncLoading();
  return AsyncData(compute(recordings.requireValue, timeblocks.requireValue));
}
