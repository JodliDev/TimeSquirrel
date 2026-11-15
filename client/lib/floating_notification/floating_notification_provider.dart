import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../database/recording/recording_dao.dart';
import '../database/timeblock/timeblock_dao.dart';
import '../methods.dart';
import '../providers/projects_provider.dart';
import '../providers/recordings_provider.dart';
import '../providers/timeblocks_provider.dart';

/// What a floating notification shows (independent of the platform it is shown on).
class FloatingNotificationState {
  final Project project;
  final String? description;

  /// The running recording, null if nothing is being recorded
  final Recording? recording;

  const FloatingNotificationState({required this.project, this.description, this.recording});

  bool get isRecording => recording != null;

  /// Stops the running recording, or starts a recording for [project] if nothing is being recorded.
  Future<void> toggleRecording(RecordingDao recordingDao, [DateTime? now]) async {
    if (recording != null) {
      await recordingDao.stopRecording(recording!, now);
    } else {
      await recordingDao.startRecording(projectId: project.id, description: description, now: now);
    }
  }

  @override
  bool operator ==(Object other) =>
      other is FloatingNotificationState &&
      other.project == project &&
      other.description == description &&
      other.recording == recording;

  @override
  int get hashCode => Object.hash(project, description, recording);
}

/// The current time, updated at the start of every minute (timeblocks and recordings have a precision of minutes).
final currentMinuteProvider = StreamProvider<DateTime>((ref) {
  final controller = StreamController<DateTime>();
  Timer? timer;
  void tick() {
    final now = DateTime.now();
    controller.add(now);
    timer = Timer(
      Duration(seconds: Duration.secondsPerMinute - now.second) - Duration(milliseconds: now.millisecond),
      tick,
    );
  }

  tick();
  ref.onDispose(() {
    timer?.cancel();
    controller.close();
  });
  return controller.stream;
});

/// The floating notification that should be shown at [now], or null if none should be shown:
/// - While a recording is running, it is shown for the recorded project (regardless of timeblocks).
/// - Otherwise, it is shown if the active timeblock has [Timeblock.hasFloatingNotification] enabled.
///
/// [recordings] and [timeblocks] are the entries of the day of [now].
FloatingNotificationState? computeFloatingNotificationState({
  required DateTime now,
  required Map<int, Project> projects,
  required List<Recording> recordings,
  required List<Timeblock> timeblocks,
}) {
  final activeRecording = recordings.where((r) => r.endTime == null && !r.startDateTime.isAfter(now)).firstOrNull;
  if (activeRecording != null) {
    final project = projects[activeRecording.projectId];
    return project == null
        ? null
        : FloatingNotificationState(project: project, description: activeRecording.description, recording: activeRecording);
  }

  final activeBlock = findActiveTimeblock(filterOverriddenTimeblocks(timeblocks, normalizeDate(now)), now);
  if (activeBlock == null || !activeBlock.hasFloatingNotification) {
    return null;
  }
  final project = projects[activeBlock.projectId];
  return project == null ? null : FloatingNotificationState(project: project, description: activeBlock.description);
}

/// Loads the entries needed by [computeFloatingNotificationState] from [db] (for code that runs outside of Riverpod).
Future<FloatingNotificationState?> loadFloatingNotificationState(AppDatabase db, DateTime now) async {
  final today = normalizeDate(now);
  return computeFloatingNotificationState(
    now: now,
    projects: {for (final project in await db.projectDao.getAllProjects()) project.id: project},
    recordings: await db.recordingDao.selectRecordingsForDay(today).get(),
    timeblocks: await db.timeblockDao.selectTimeblocksForDay(today).get(),
  );
}

/// The next time after [now] at which [computeFloatingNotificationState] might change because a timeblock starts or ends,
/// or null if no timeblock with [Timeblock.hasFloatingNotification] occurs within [lookAhead] days.
Future<DateTime?> loadNextFloatingNotificationChange(AppDatabase db, DateTime now, {int lookAhead = 7}) async {
  for (var dayOffset = 0; dayOffset <= lookAhead; dayOffset++) {
    final day = addDays(normalizeDate(now), dayOffset);
    final timeblocks = filterOverriddenTimeblocks(await db.timeblockDao.selectTimeblocksForDay(day).get(), day);
    // Other timeblocks matter as well, as they might be the active timeblock instead of one with a floating notification
    if (timeblocks.any((block) => block.hasFloatingNotification)) {
      final next = nextTimeblockChange(timeblocks, day, now);
      if (next != null) {
        return next;
      }
    }
  }
  return null;
}

/// A floating notification that will be shown because a timeblock with [Timeblock.hasFloatingNotification] starts.
class UpcomingFloatingNotification {
  final DateTime time;
  final FloatingNotificationState state;

  const UpcomingFloatingNotification(this.time, this.state);
}

/// The times after [now] (within [lookAhead] days) at which a timeblock with [Timeblock.hasFloatingNotification]
/// becomes the active timeblock (see [computeFloatingNotificationState]), at most [limit] of them.
/// Recordings are ignored, as it is not known whether something will be recorded at that time.
Future<List<UpcomingFloatingNotification>> loadUpcomingFloatingNotifications(
  AppDatabase db,
  DateTime now, {
  int lookAhead = 7,
  int limit = 60,
}) async {
  final projects = {for (final project in await db.projectDao.getAllProjects()) project.id: project};
  final upcoming = <UpcomingFloatingNotification>[];
  for (var dayOffset = 0; dayOffset <= lookAhead && upcoming.length < limit; dayOffset++) {
    final day = addDays(normalizeDate(now), dayOffset);
    final timeblocks = filterOverriddenTimeblocks(await db.timeblockDao.selectTimeblocksForDay(day).get(), day);
    if (!timeblocks.any((block) => block.hasFloatingNotification)) {
      continue;
    }
    // Only a change of the active timeblock shows a new notification
    var previous = dayOffset == 0 ? findActiveTimeblock(timeblocks, now) : null;
    final after = dayOffset == 0 ? now : day.subtract(const Duration(microseconds: 1));
    final nextDay = addDays(day, 1);
    for (var time = nextTimeblockChange(timeblocks, day, after);
        time != null && time.isBefore(nextDay) && upcoming.length < limit;
        time = nextTimeblockChange(timeblocks, day, time)) {
      final active = findActiveTimeblock(timeblocks, time);
      final project = projects[active?.projectId];
      if (active != null && active != previous && active.hasFloatingNotification && project != null) {
        upcoming.add(UpcomingFloatingNotification(time, FloatingNotificationState(project: project, description: active.description)));
      }
      previous = active;
    }
  }
  return upcoming;
}

/// The floating notification that should be shown right now (see [computeFloatingNotificationState]).
final floatingNotificationStateProvider = Provider<FloatingNotificationState?>((ref) {
  final now = ref.watch(currentMinuteProvider).asData?.value ?? DateTime.now();
  final today = normalizeDate(now);
  return computeFloatingNotificationState(
    now: now,
    projects: ref.watch(allProjectsMapProvider).asData?.value ?? {},
    recordings: ref.watch(recordingsForDayProvider(today)).asData?.value ?? [],
    timeblocks: ref.watch(timeblocksForDayProvider(today)).asData?.value ?? [],
  );
});
