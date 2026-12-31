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

  Future<Recording?> getRecording(int id) =>
      (select(recordings)..where((r) => r.id.equals(id))).getSingleOrNull();

  /// The latest recording of the user [ownUserId] (see [isOwn]) that has not been stopped yet, on any day
  Future<Recording?> getOpenRecording(int? ownUserId) => (select(recordings)
        ..where((r) => r.endTime.isNull() & isOwn(r, ownUserId))
        ..orderBy([(r) => OrderingTerm.desc(r.date), (r) => OrderingTerm.desc(r.startTime)])
        ..limit(1))
      .getSingleOrNull();

  /// If [entry] has no syncIdHash, it is only inserted if it does not exist yet (see [insertNewEntry])
  Future<int> insertRecording(RecordingsCompanion entry) async {
    final isTeam = await isTeamProject(entry.projectHashId.value);
    if (!entry.syncIdHash.present || entry.syncIdHash.value.isEmpty) {
      return insertNewEntry(entry, isTeam: isTeam);
    }
    entry = entry.copyWith(isTeam: Value(isTeam));
    return into(recordings).insert(entry);
  }

  Future<bool> updateRecording(Recording entry, [bool silent = false]) async {
    entry = entry.copyWith(isTeam: await isTeamProject(entry.projectHashId));
    return update(recordings).replace(silent ? entry : entry.toCompanion(false).copyWith(lastChange: Value.absent(), needsUpload: const Value(true)));
  }

  /// Starts a recording at [now].
  /// If the last recording of the user on that day was stopped and has the same project, description and payment, it
  /// is continued instead: it runs again and the time since it was stopped becomes a break.
  /// Returns the id of the started or continued recording.
  Future<int> startRecording({
    required String projectHashId,
    String? description,
    String paymentType = paymentTypeNone,
    int? payment,
    DateTime? now,
  }) async {
    final current = now ?? clock.now();
    final today = normalizeDate(current);
    final nowTime = WallTime.fromDateTime(current);
    final userId = (await db.syncStates.getSyncState())?.userId;
    return transaction(() async {
      final last = await (select(recordings)
            ..where((r) => r.date.isValue(const DateConverter().toSql(today)) & isOwn(r, userId))
            ..orderBy([(r) => OrderingTerm.desc(r.startTime)])
            ..limit(1))
          .getSingleOrNull();
      final lastEnd = last?.endTime;
      if (last != null &&
          lastEnd != null &&
          !lastEnd.isAfter(nowTime) &&
          last.projectHashId == projectHashId &&
          (last.description ?? '') == (description ?? '') &&
          last.paymentType == paymentType &&
          last.payment == payment) {
        await updateRecording(last.copyWith(
          endTime: const Value(null),
          breaks: lastEnd.isBefore(nowTime)
              ? [...last.breaks, RecordingBreak(start: lastEnd, end: nowTime)]
              : last.breaks,
        ));
        return last.id;
      }
      return insertRecording(
        RecordingsCompanion.insert(
          projectHashId: projectHashId,
          description: Value(description),
          paymentType: Value(paymentType),
          payment: Value(payment),
          date: today,
          startTime: nowTime,
          endTime: const Value(null),
        ),
      );
    });
  }

  /// Stops [recording] at [stopTime] and adds the break its project requires (see [withAutoBreak]).
  Future<bool> stopRecording(Recording recording, [DateTime? stopTime]) async {
    final current = stopTime ?? clock.now();
    if (normalizeDate(current).isAfter(recording.date)) {
      await _splitAcrossDays(recording, current, keepOpen: false);
      return true;
    }
    final updated = recording.copyWith(
      endTime: Value(WallTime.fromDateTime(current)),
    );
    return updateRecording(withAutoBreak(updated, await _projectOf(recording)));
  }

  /// Adds the break that the project of the recording with [id] requires (see [withAutoBreak])
  Future<void> addAutoBreak(int id) async {
    final recording = await getRecording(id);
    if (recording == null) return;
    final updated = withAutoBreak(recording, await _projectOf(recording));
    if (!identical(updated, recording)) await updateRecording(updated);
  }

  Future<Project?> _projectOf(Recording recording) {
    return (select(projects)..where((p) => p.syncIdHash.equals(recording.projectHashId))).getSingleOrNull();
  }

  /// [recording] with the breaks that [project] requires (see [Projects.autoBreakAfter]): once the recorded time
  /// exceeds the limit, the missing break time is added at the moment the limit was reached. The break is never
  /// longer than the time recorded past the limit, so the recorded time never drops below the limit.
  /// Running recordings are returned unchanged.
  static Recording withAutoBreak(Recording recording, Project? project) {
    final after = project?.autoBreakAfter;
    final length = project?.autoBreakDuration;
    final end = recording.endDateTime;
    if (after == null || length == null || after <= 0 || length <= 0 || end == null) return recording;

    var missing = Duration(minutes: length) - recording.breakDuration;
    var untilLimit = Duration(minutes: after);
    final added = <RecordingBreak>[];
    for (final interval in recording.workIntervals(end)) {
      if (missing <= Duration.zero) break;
      final intervalLength = interval.end.difference(interval.start);
      if (untilLimit >= intervalLength) {
        untilLimit -= intervalLength;
        continue;
      }
      final breakStart = interval.start.add(untilLimit);
      untilLimit = Duration.zero;
      final available = interval.end.difference(breakStart);
      final breakLength = available < missing ? available : missing;
      added.add(RecordingBreak(
        start: WallTime.fromDateTime(breakStart),
        end: WallTime.fromDateTime(breakStart.add(breakLength)),
      ));
      missing -= breakLength;
    }
    if (added.isEmpty) return recording;
    return recording.copyWith(
      breaks: RecordingBreak.normalize([...recording.breaks, ...added], recording.startTime, recording.endTime!),
    );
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
  /// Breaks are added to the recordings that end (see [withAutoBreak]).
  Future<void> _splitAcrossDays(Recording recording, DateTime until, {required bool keepOpen}) {
    final lastDay = normalizeDate(until);
    return transaction(() async {
      final project = await _projectOf(recording);
      await updateRecording(withAutoBreak(recording.copyWith(endTime: const Value(lastWallTime)), project));
      for (var day = _nextDay(recording.date); !day.isAfter(lastDay); day = _nextDay(day)) {
        if (day != lastDay) {
          await _insertDayPiece(recording, day, lastWallTime, project);
        } else if (keepOpen) {
          await _insertDayPiece(recording, day, null, project);
        } else if (until.isAfter(day)) {
          await _insertDayPiece(recording, day, WallTime.fromDateTime(until), project);
        }
      }
    });
  }

  DateTime _nextDay(DateTime day) => DateTime(day.year, day.month, day.day + 1);

  /// Inserts the part of [original] that falls on [day].
  /// Its syncIdHash is derived from [original], so other devices splitting the same recording create identical entries.
  /// Breaks of [original] lie on its own day, the piece only gets the breaks [project] requires.
  Future<void> _insertDayPiece(Recording original, DateTime day, WallTime? endTime, Project? project) async {
    final syncIdHash = deriveSyncIdHash(original.syncIdHash, day.toIso8601String().substring(0, 10));
    if (await getEntryBySyncIdHash(syncIdHash) != null) return;
    const startTime = WallTime(hour: 0, minute: 0);
    final piece = withAutoBreak(
      original.copyWith(date: day, startTime: startTime, endTime: Value(endTime), breaks: const []),
      project,
    );
    await insertRecording(
      RecordingsCompanion.insert(
        projectHashId: original.projectHashId,
        description: Value(original.description),
        paymentType: Value(original.paymentType),
        payment: Value(original.payment),
        date: day,
        startTime: startTime,
        endTime: Value(endTime),
        breaks: Value(piece.breaks),
        syncIdHash: Value(syncIdHash),
      ),
    );
  }

  @override
  Future<Recording> getFromJson(Map<String, dynamic> map) async {
    // Entries from older clients do not have breaks
    map['breaks'] ??= <dynamic>[];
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
