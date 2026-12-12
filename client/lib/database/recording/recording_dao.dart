import 'package:clock/clock.dart';
import 'package:drift/drift.dart';

import '../../constants.dart';
import '../../methods.dart';
import '../database.dart';
import '../syncable_dao.dart';
import '../tables.dart';

part 'recording_dao.g.dart';

@DriftAccessor(tables: [Recordings, Projects])
class RecordingDao extends DatabaseAccessor<AppDatabase> with _$RecordingDaoMixin, SyncableDao<Recording> {
  RecordingDao(super.attachedDatabase);

  /// Whether a recording belongs to the user [ownUserId] (null if sync is not set up): personal recordings and team
  /// recordings created by this user. Team recordings of other members are synced with the `readRecordings` permission.
  static Expression<bool> isOwn(Recordings r, int? ownUserId) =>
      r.isTeam.not() | r.userId.isNull() | (ownUserId == null ? const Constant(false) : r.userId.equals(ownUserId));

  /// All recordings of the user [ownUserId] (see [isOwn])
  Stream<List<Recording>> watchOwnRecordings(int? ownUserId) {
    return (select(recordings)..where((r) => isOwn(r, ownUserId))).watch();
  }

  /// All recordings, including the team recordings of other members
  Future<List<Recording>> getAllRecordings() {
    return select(recordings).get();
  }

  /// The team recordings that the team member [userId] created
  Stream<List<Recording>> watchRecordingsOfMember(int userId) {
    return (select(recordings)..where((r) => r.isTeam & r.userId.equals(userId))).watch();
  }

  /// All team recordings: the own ones and those of other members (which are only synced with the `readRecordings`
  /// permission)
  Stream<List<Recording>> watchTeamRecordings() {
    return (select(recordings)..where((r) => r.isTeam)).watch();
  }

  /// The recordings of the user [ownUserId] (see [isOwn]) on [date], ordered by start time
  Stream<List<Recording>> watchOwnRecordingsForDay(DateTime date, int? ownUserId) {
    return (select(recordings)
          ..where((r) => r.date.isValue(const DateConverter().toSql(date)) & isOwn(r, ownUserId))
          ..orderBy([(r) => OrderingTerm(expression: r.startTime)]))
        .watch();
  }

  /// The recording of the user [ownUserId] (see [isOwn]) that is running at [now], joined with its project
  JoinedSelectStatement<HasResultSet, dynamic> selectActiveRecording(DateTime now, int? ownUserId) {
    final nowTime = WallTime.fromDateTime(now);
    return select(recordings)
        .join([innerJoin(projects, projects.syncIdHash.equalsExp(recordings.projectHashId))])
      ..where(
          recordings.date.isValue(const DateConverter().toSql(now))
          & recordings.endTime.isNull()
          & recordings.startTime.isSmallerOrEqualValue(const WallTimeConverter().toSql(nowTime))
          & isOwn(recordings, ownUserId)
      )
      ..limit(1);
  }
  /// The recording of the user [ownUserId] (see [isOwn]) on [day] that has not been stopped yet, joined with its
  /// project. Independent of the time of day, so it does not have to be watched again every minute.
  Stream<TypedResult?> watchOpenRecording(DateTime day, int? ownUserId) {
    return (select(recordings)
          .join([innerJoin(projects, projects.syncIdHash.equalsExp(recordings.projectHashId))])
      ..where(recordings.date.isValue(const DateConverter().toSql(day)) & recordings.endTime.isNull() & isOwn(recordings, ownUserId))
      ..limit(1))
        .watchSingleOrNull();
  }

  Future<int> insertRecording(RecordingsCompanion entry) async {
    if (!entry.syncIdHash.present || entry.syncIdHash.value.isEmpty) {
      final syncIdHash = calculateSyncIdHash(entry);
      entry = entry.copyWith(syncIdHash: Value(syncIdHash));
    }
    entry = entry.copyWith(isTeam: Value(await isTeamProject(entry.projectHashId.value)));
    return into(recordings).insert(entry);
  }

  Future<bool> updateRecording(Recording entry, [bool silent = false]) async {
    entry = entry.copyWith(isTeam: await isTeamProject(entry.projectHashId));
    return update(recordings).replace(silent ? entry : entry.toCompanion(false).copyWith(lastChange: Value.absent(), needsUpload: const Value(true)));
  }

  Future<int> startRecording({
    required String projectHashId,
    String? description,
    String paymentType = paymentTypeNone,
    int? payment,
    DateTime? now,
  }) async {
    final current = now ?? clock.now();
    return insertRecording(
      RecordingsCompanion.insert(
        projectHashId: projectHashId,
        description: Value(description),
        paymentType: Value(paymentType),
        payment: Value(payment),
        date: normalizeDate(current),
        startTime: WallTime.fromDateTime(current),
        endTime: const Value(null),
      ),
    );
  }

  Future<bool> stopRecording(Recording recording, [DateTime? stopTime]) async {
    final current = stopTime ?? clock.now();
    if (normalizeDate(current).isAfter(recording.date)) {
      await _splitAcrossDays(recording, current, keepOpen: false);
      return true;
    }
    final updated = recording.copyWith(
      endTime: Value(WallTime.fromDateTime(current)),
    );
    return updateRecording(updated);
  }

  /// Splits all open recordings from days before [now] so that no recording spans over midnight.
  /// The recording for the day of [now] stays open.
  /// Team recordings of other members are not split, they are split by the devices of their member.
  Future<void> splitOpenRecordingsSpanningMidnight([DateTime? now]) async {
    final current = now ?? clock.now();
    final today = normalizeDate(current);
    final userId = (await db.syncStates.getSyncState())?.userId;
    return transaction(() async {
      final openRecordings = await (select(recordings)
            ..where((r) => r.endTime.isNull() & r.date.isSmallerThanValue(const DateConverter().toSql(today)))
            ..where((r) => isOwn(r, userId)))
          .get();
      for (final recording in openRecordings) {
        await _splitAcrossDays(recording, current, keepOpen: true);
      }
    });
  }

  /// Ends [recording] at the end of its day and creates a recording for each following day until the day of [until].
  /// The last recording ends at [until], or stays open if [keepOpen] is true.
  Future<void> _splitAcrossDays(Recording recording, DateTime until, {required bool keepOpen}) {
    final lastDay = normalizeDate(until);
    return transaction(() async {
      await updateRecording(recording.copyWith(endTime: const Value(lastWallTime)));
      for (var day = _nextDay(recording.date); !day.isAfter(lastDay); day = _nextDay(day)) {
        if (day != lastDay) {
          await _insertDayPiece(recording, day, lastWallTime);
        } else if (keepOpen) {
          await _insertDayPiece(recording, day, null);
        } else if (until.isAfter(day)) {
          await _insertDayPiece(recording, day, WallTime.fromDateTime(until));
        }
      }
    });
  }

  DateTime _nextDay(DateTime day) => DateTime(day.year, day.month, day.day + 1);

  /// Inserts the part of [original] that falls on [day].
  /// Its syncIdHash is derived from [original], so other devices splitting the same recording create identical entries.
  Future<void> _insertDayPiece(Recording original, DateTime day, WallTime? endTime) async {
    final syncIdHash = deriveSyncIdHash(original.syncIdHash, day.toIso8601String().substring(0, 10));
    if (await getEntryBySyncIdHash(syncIdHash) != null) return;
    await insertRecording(
      RecordingsCompanion.insert(
        projectHashId: original.projectHashId,
        description: Value(original.description),
        paymentType: Value(original.paymentType),
        payment: Value(original.payment),
        date: day,
        startTime: const WallTime(hour: 0, minute: 0),
        endTime: Value(endTime),
        syncIdHash: Value(syncIdHash),
      ),
    );
  }

  @override
  Future<Recording> getFromJson(Map<String, dynamic> map) async {
    return Recording.fromJson(map);
  }

  @override
  Future<Map<String, dynamic>> mapToJson(Recording entry) async {
    return entry.toJson();
  }

  @override
  UpdateCompanion<Recording> getCompanion(Recording entry) {
    return entry.toCompanion(false).copyWith(id: Value.absent());
  }

  @override
  DateTime getLastChange(Recording entry) {
    return entry.lastChange;
  }

  @override
  String getSyncIdHash(Recording entry) {
    return entry.syncIdHash;
  }

  @override
  TableInfo<SyncableTable, Recording> getTableInfo() {
    return recordings;
  }
}
