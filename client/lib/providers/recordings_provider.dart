import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database.dart';
import 'timeblocks_provider.dart' show normalizeDate, isSameCalendarDay;

final allRecordingsProvider = StreamProvider<List<Recording>>((ref) {
  final db = ref.watch(AppDatabase.provider);
  return db.watchAllRecordings();
});

List<Recording> getRecordingsForDay(List<Recording> recordings, DateTime targetDate) {
  final filtered = recordings
      .where((r) => isSameCalendarDay(r.date, targetDate))
      .toList();

  filtered.sort((a, b) {
    return a.startTime.compareTo(b.startTime);
  });

  return filtered;
}

class RecordingsNotifier {
  final AppDatabase db;

  RecordingsNotifier(this.db);

  Future<int> startRecording({
    required int projectId,
    String description = '',
    DateTime? now,
  }) async {
    final current = now ?? DateTime.now();
    return db.insertRecording(
      RecordingsCompanion.insert(
        projectId: projectId,
        description: Value(description),
        date: normalizeDate(current),
        startTime: current,
        endTime: const Value(null),
      ),
    );
  }

  Future<bool> stopRecording(Recording recording, [DateTime? stopTime]) async {
    final current = stopTime ?? DateTime.now();
    final updated = recording.copyWith(
      endTime: Value(current),
    );
    return db.updateRecording(updated);
  }

  Future<bool> updateRecording(Recording recording) async {
    return db.updateRecording(recording);
  }

  Future<int> deleteRecording(int id) async {
    return db.deleteRecording(id);
  }
}

final recordingsNotifierProvider = Provider<RecordingsNotifier>((ref) {
  final db = ref.watch(AppDatabase.provider);
  return RecordingsNotifier(db);
});
