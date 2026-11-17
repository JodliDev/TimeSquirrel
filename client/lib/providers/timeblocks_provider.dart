import 'package:drift/drift.dart';
import 'package:time_squirrel_client/database/timeblock/timeblock_dao.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database.dart';

final allTimeblocksProvider = StreamProvider<List<Timeblock>>((ref) {
  final db = ref.watch(AppDatabase.provider);
  return db.timeblockDao.watchAllTimeblocks();
});

final timeblocksForDayProvider = StreamProvider.family<List<Timeblock>, DateTime>((ref, date) {
  final db = ref.watch(AppDatabase.provider);
  return db.timeblockDao.watchTimeblocksForDay(date);
});

final activeTimeblockProvider = StreamProvider.family<TypedResult?, DateTime>((ref, date) {
  final db = ref.watch(AppDatabase.provider);
  return db.timeblockDao.watchActiveTimeblock(date);
});

TimeblockDao getTimeblockDb(WidgetRef ref) {
  final db = ref.read(AppDatabase.provider);
  return db.timeblockDao;
}