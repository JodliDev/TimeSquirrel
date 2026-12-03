import 'package:drift/drift.dart';
import 'package:time_squirrel_client/database/recording/recording_dao.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database.dart';

final allRecordingsProvider = StreamProvider<List<Recording>>((ref) {
  final db = ref.watch(AppDatabase.provider);
  return db.recordingDao.watchAllRecordings();
});

final recordingsForDayProvider = StreamProvider.family<List<Recording>, DateTime>((ref, date) {
  final db = ref.watch(AppDatabase.provider);
  return db.recordingDao.watchRecordingsForDay(date);
});

/// The recording on the given day that has not been stopped yet (see [RecordingDao.watchOpenRecording])
final openRecordingProvider = StreamProvider.family<TypedResult?, DateTime>((ref, day) {
  final db = ref.watch(AppDatabase.provider);
  return db.recordingDao.watchOpenRecording(day);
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
