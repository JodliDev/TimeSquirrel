import '../database/database.dart';
import '../methods.dart';

/// What a button outside of the app (of a notification or a home screen widget) offered when it was tapped.
enum RecordingAction {
  start,
  stop;

  /// Null if [name] is not one of the actions
  static RecordingAction? tryParse(String? name) => values.asNameMap()[name];
}

/// Starts or stops a recording from outside of the app, where the button may be outdated: another device can have
/// started or stopped a recording since the last sync. So this calls [sync] first and then only does what the button
/// offered: the recording that was shown is stopped if it is still running, and [start] is only called if nothing is
/// running. If the sync fails, the local state is used.
///
/// [recordingId] is the recording that the button stops (default: the one that is running locally before the sync).
/// The recording starts or ends at [now], when the button was tapped, no matter how long the sync takes.
Future<void> runRecordingAction(
  AppDatabase db,
  RecordingAction action, {
  int? recordingId,
  required DateTime now,
  Future<void> Function()? sync,
  required Future<void> Function() start,
}) async {
  final dao = db.recordingDao;
  Future<Recording?> getOpenRecording() async => dao.getOpenRecording((await db.syncStates.getSyncState())?.userId);

  // Found before the sync, as this is what the button showed
  final shown = recordingId == null ? await getOpenRecording() : await dao.getRecording(recordingId);

  await sync?.call();
  // The app normally does this when it starts. Not before the sync: it changes the recording, which would replace the
  // changes of other devices
  await dao.splitOpenRecordingsSpanningMidnight(now);

  switch (action) {
    case RecordingAction.start:
      if (await getOpenRecording() == null) await start();
    case RecordingAction.stop:
      if (shown == null || shown.endTime != null) return;
      var recording = await dao.getRecording(shown.id);
      if (recording != null && recording.date.isBefore(normalizeDate(now)) && recording.endTime == lastWallTime) {
        // It was split at midnight, so it continues as another recording today
        recording = await getOpenRecording();
      }
      if (recording == null || recording.endTime != null) return;
      final ownUserId = (await db.syncStates.getSyncState())?.userId;
      final team = await db.teamStates.getTeamState();
      // There is no dialog outside of the app, so actions without the permission of the team are ignored
      if (team.canEdit(ownUserId: ownUserId, table: recordingsTable, isTeam: recording.isTeam, userId: recording.userId)) {
        await dao.stopRecording(recording, now);
      }
  }
}
