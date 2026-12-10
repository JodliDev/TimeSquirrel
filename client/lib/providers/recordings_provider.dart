import 'package:drift/drift.dart';
import 'package:time_squirrel_client/database/recording/recording_dao.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database.dart';
import 'sync_service_provider.dart';

/// The id of the user in the sync account (null if sync is not set up), to tell own recordings apart from the
/// recordings of other team members (see [RecordingDao.isOwn])
Future<int?> _ownUserId(Ref ref) => ref.watch(syncStateProvider.selectAsync((state) => state?.userId));

/// All recordings of this user, without the recordings of other team members
final ownRecordingsProvider = StreamProvider<List<Recording>>((ref) async* {
  final db = ref.watch(AppDatabase.provider);
  yield* db.recordingDao.watchOwnRecordings(await _ownUserId(ref));
});

/// The team recordings of the team member with the given user id
final memberRecordingsProvider = StreamProvider.family<List<Recording>, int>((ref, userId) {
  final db = ref.watch(AppDatabase.provider);
  return db.recordingDao.watchRecordingsOfMember(userId);
});

/// The recordings of this user on the given day (without the recordings of other team members)
final recordingsForDayProvider = StreamProvider.family<List<Recording>, DateTime>((ref, date) async* {
  final db = ref.watch(AppDatabase.provider);
  yield* db.recordingDao.watchOwnRecordingsForDay(date, await _ownUserId(ref));
});

/// The recording of this user on the given day that has not been stopped yet (see [RecordingDao.watchOpenRecording])
final openRecordingProvider = StreamProvider.family<TypedResult?, DateTime>((ref, day) async* {
  final db = ref.watch(AppDatabase.provider);
  yield* db.recordingDao.watchOpenRecording(day, await _ownUserId(ref));
});

RecordingDao getRecordingDb(WidgetRef ref) {
  final db = ref.read(AppDatabase.provider);
  return db.recordingDao;
}


/// Splits open recordings from previous days once when the app starts, so recordings never span over midnight
final splitOpenRecordingsOnStartProvider = FutureProvider<void>((ref) {
  final db = ref.watch(AppDatabase.provider);
  return db.recordingDao.splitOpenRecordingsSpanningMidnight();
});
