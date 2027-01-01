import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../database/database.dart';
import '../../providers/projects_provider.dart';
import '../floating_notification_provider.dart';

/// The syncIdHash of the project the user selected in the floating window for the next recording (like in the
/// recording controls of the main window). Null if none was selected: it is reset when the active timeblock or recording
/// changes.
final floatingWindowProjectProvider =
    NotifierProvider<FloatingWindowProjectNotifier, String?>(FloatingWindowProjectNotifier.new);

class FloatingWindowProjectNotifier extends Notifier<String?> {
  @override
  String? build() {
    ref.watch(floatingNotificationStateProvider
        .select((state) => (state?.recording?.id, state?.timeblock?.id, state?.timeblock?.projectHashId)));
    return null;
  }

  /// The projects that can be selected, sorted by name: recordings can not be added to all team projects
  Future<List<Project>> listProjects() async {
    final db = ref.read(AppDatabase.provider);
    final team = await db.teamStates.getTeamState();
    final projects = await db.projectDao.getAllProjects();
    return projects.where((project) => !project.isTeam || team.canCreate(recordingsTable)).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  /// Moves the running recording to [project], or selects it for the next recording if nothing is being recorded
  Future<void> select(Project project) async {
    final db = ref.read(AppDatabase.provider);
    final recordingId = ref.read(floatingNotificationStateProvider)?.recording?.id;
    if (recordingId == null) {
      state = project.syncIdHash;
    } else {
      // Loaded again, since it might have been stopped or changed in the meantime
      final recording = await db.recordingDao.getRecording(recordingId);
      if (recording == null || recording.endTime != null || recording.projectHashId == project.syncIdHash) return;
      await db.recordingDao.updateRecording(recording.copyWith(
        projectHashId: project.syncIdHash,
        paymentType: project.defaultPaymentType,
        payment: Value(project.defaultPayment),
      ));
    }
    await db.settingsDao.saveString(SettingsKey.lastRecordingProject, project.syncIdHash);
  }
}

/// What the floating window shows: the [floatingNotificationStateProvider] with the project the user selected
/// (see [floatingWindowProjectProvider])
final floatingWindowStateProvider = Provider<FloatingNotificationState?>((ref) {
  final state = ref.watch(floatingNotificationStateProvider);
  final selected = ref.watch(floatingWindowProjectProvider);
  if (selected == null || (state?.isRecording ?? false)) return state;
  // The project might have been deleted
  final project = ref.watch(allProjectsMapProvider).value?[selected];
  if (project == null) return state;
  return FloatingNotificationState(
    day: state?.day ?? ref.watch(currentMinuteProvider).value ?? clock.now(),
    project: project,
    timeblock: state?.timeblock,
  );
});
