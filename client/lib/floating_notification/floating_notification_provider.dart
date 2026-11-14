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
final currentMinuteProvider = StreamProvider<DateTime>((ref) async* {
  while (true) {
    final now = DateTime.now();
    yield now;
    await Future.delayed(
      Duration(seconds: Duration.secondsPerMinute - now.second) - Duration(milliseconds: now.millisecond),
    );
  }
});

/// The floating notification that should be shown right now, or null if none should be shown:
/// - While a recording is running, it is shown for the recorded project (regardless of timeblocks).
/// - Otherwise, it is shown if the active timeblock has [Timeblock.hasFloatingNotification] enabled.
final floatingNotificationStateProvider = Provider<FloatingNotificationState?>((ref) {
  final now = ref.watch(currentMinuteProvider).asData?.value ?? DateTime.now();
  final today = normalizeDate(now);
  final projects = ref.watch(allProjectsMapProvider).asData?.value ?? {};
  final recordings = ref.watch(recordingsForDayProvider(today)).asData?.value ?? [];

  final activeRecording = recordings.where((r) => r.endTime == null && !r.startDateTime.isAfter(now)).firstOrNull;
  if (activeRecording != null) {
    final project = projects[activeRecording.projectId];
    return project == null
        ? null
        : FloatingNotificationState(project: project, description: activeRecording.description, recording: activeRecording);
  }

  final timeblocks = ref.watch(timeblocksForDayProvider(today)).asData?.value ?? [];
  final activeBlock = findActiveTimeblock(filterOverriddenTimeblocks(timeblocks, today), now);
  if (activeBlock == null || !activeBlock.hasFloatingNotification) {
    return null;
  }
  final project = projects[activeBlock.projectId];
  return project == null ? null : FloatingNotificationState(project: project, description: activeBlock.description);
});
