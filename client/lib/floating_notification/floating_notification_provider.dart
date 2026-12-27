import 'package:clock/clock.dart';
import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../database/recording/recording_dao.dart';
import '../database/timeblock/timeblock_dao.dart';
import '../methods.dart';
import '../providers/show_recording_floating_notification_provider.dart';
import '../providers/projects_provider.dart';
import '../providers/recordings_provider.dart';
import '../providers/timeblocks_provider.dart';

/// What a floating notification shows (independent of the platform it is shown on).
class FloatingNotificationState {
  final Project project;
  final Timeblock? timeblock;
  final DateTime day;

  /// The running recording, null if nothing is being recorded
  final Recording? recording;

  const FloatingNotificationState({required this.day, required this.project, this.timeblock, this.recording});

  bool get isRecording => recording != null;

  String? getDescription() {
    return recording?.description ?? timeblock?.description;
  }

  DateTime getStartDate() {
    final block = timeblock;
    return block != null ? combineDateAndTime(day, block.startTime) : recording!.startTime.onDate(day);
  }

  /// When the notification of a timeblock should disappear, null while recording (it is shown until it is stopped)
  DateTime? getEndDate() {
    final block = timeblock;
    return block != null && recording == null ? combineDateAndTime(day, block.endTime) : null;
  }

  /// Stops the running recording, or starts a recording for [project] if nothing is being recorded.
  Future<void> toggleRecording(RecordingDao recordingDao, [DateTime? now]) async {
    if (recording != null) {
      await recordingDao.stopRecording(recording!, now);
    } else if (await recordingDao.db.projectDao.canCreateIn(project.syncIdHash, recordingsTable)) {
      // Notifications can not show a dialog, so team projects without the permission are ignored
      await recordingDao.startRecording(projectHashId: project.syncIdHash, description: getDescription(), now: now);
    }
  }
}

/// The current time, updated at the start of every minute (timeblocks and recordings have a precision of minutes).
final currentMinuteProvider = StreamProvider<DateTime>((ref) {
  final controller = StreamController<DateTime>();
  Timer? timer;
  void tick() {
    final now = clock.now();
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

FloatingNotificationState? computeActiveNotificationState({
  required DateTime now,
  required AppDatabase db,
  required TypedResult? recordingJoin,
  required Timeblock? activeTimeblock,
  required Project? timeblockProject,
}) {
  if (recordingJoin != null) {
    final project = recordingJoin.readTable(db.projects);
    final recording = recordingJoin.readTable(db.recordings);
    return FloatingNotificationState(day: now, project: project, recording: recording);
  }

  // The project can be missing while it is still being synced
  if (activeTimeblock != null && timeblockProject != null && activeTimeblock.hasFloatingNotification) {
    return FloatingNotificationState(day: now, project: timeblockProject, timeblock: activeTimeblock);
  }

  return null;
}

Future<FloatingNotificationState?> getActiveNotification({
  required DateTime now,
  required AppDatabase db,
}) async {
  final activeTimeblock = await db.timeblockDao.getActiveTimeblock(now);
  return computeActiveNotificationState(
    now: now,
    db: db,
    recordingJoin: await db.recordingDao
        .selectActiveRecording(now, (await db.syncStates.getSyncState())?.userId)
        .getSingleOrNull(),
    activeTimeblock: activeTimeblock,
    timeblockProject: activeTimeblock == null
        ? null
        : await db.projectDao.getProjectBySyncIdHash(activeTimeblock.projectHashId),
  );
}

/// Null instead of [state] if it shows a running recording and those are disabled or locked
/// (see [showRecordingFloatingNotificationProvider]). For notifications that are updated without Riverpod.
Future<FloatingNotificationState?> withoutHiddenRecording(AppDatabase db, FloatingNotificationState? state) async {
  if (state != null && state.isRecording && !await loadShowRecordingFloatingNotification(db)) {
    return null;
  }
  return state;
}

/// How many days [nextFloatingNotificationChange] looks ahead (a monthly recurring timeblock is found)
const _maxDaysToLookAhead = 31;

/// The first time after [now] at which a timeblock with a floating notification starts or ends
/// (so the notification has to be shown or removed), or null if there is none in the next [_maxDaysToLookAhead] days.
Future<DateTime?> nextFloatingNotificationChange(AppDatabase db, DateTime now) async {
  final today = normalizeDate(now);
  for (var dayOffset = 0; dayOffset <= _maxDaysToLookAhead; dayOffset++) {
    final day = addDays(today, dayOffset);
    final timeblocks = filterOverriddenTimeblocks(await db.timeblockDao.selectTimeblocksForDay(day).get(), day)
        .where((block) => block.hasFloatingNotification)
        .toList();
    final next = nextTimeblockChange(timeblocks, day, now);
    if (next != null) {
      return next;
    }
  }
  return null;
}

/// The floating notification that should be shown right now (see [computeActiveNotificationState]).
/// Null while recording if those are disabled or locked (see [showRecordingFloatingNotificationProvider]).
///
/// The database is watched per day (not per minute): watching a new query every minute would make the state
/// null while it loads, which closes and reopens the floating window on desktop platforms.
final floatingNotificationStateProvider = Provider<FloatingNotificationState?>((ref) {
  final now = ref.watch(currentMinuteProvider).asData?.value ?? clock.now();
  final day = normalizeDate(now);
  final db = ref.watch(AppDatabase.provider);
  final timeblocks = ref.watch(timeblocksForDayProvider(day)).asData?.value ?? const [];
  final activeTimeblock = findActiveTimeblock(filterOverriddenTimeblocks(timeblocks, day), now);
  final state = computeActiveNotificationState(
    now: now,
    db: db,
    recordingJoin: ref.watch(openRecordingProvider(day)).asData?.value,
    activeTimeblock: activeTimeblock,
    timeblockProject: ref.watch(allProjectsMapProvider).value?[activeTimeblock?.projectHashId],
  );
  if (state != null && state.isRecording && !(ref.watch(showRecordingFloatingNotificationProvider).value ?? false)) {
    return null;
  }
  return state;
});
