import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Colors;
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/database/recording/recording_dao.dart';
import 'package:time_squirrel_client/database/tables.dart';
import 'package:time_squirrel_client/statistics/statistics.dart';
import 'package:time_squirrel_client/timesheets/timesheet.dart';

import 'helpers/test_database.dart';

final _day = DateTime(2026, 10, 19);

WallTime _t(int hour, [int minute = 0]) => WallTime(hour: hour, minute: minute);

DateTime _at(int hour, [int minute = 0]) => _t(hour, minute).onDate(_day);

RecordingBreak _break(int startHour, int startMinute, int endHour, int endMinute) =>
    RecordingBreak(start: _t(startHour, startMinute), end: _t(endHour, endMinute));

Recording _recording(WallTime start, WallTime? end, {List<RecordingBreak> breaks = const [], int? payment}) => Recording(
      id: 1,
      lastChange: DateTime(2026),
      syncIdHash: 'recording1',
      isTeam: false,
      needsUpload: false,
      projectHashId: 'p1',
      date: _day,
      startTime: start,
      endTime: end,
      paymentType: payment == null ? paymentTypeNone : paymentTypeHourly,
      payment: payment,
      breaks: breaks,
    );

Project _project({int? autoBreakAfter, int? autoBreakDuration}) => Project(
      id: 1,
      lastChange: DateTime(2026),
      syncIdHash: 'p1',
      isTeam: false,
      needsUpload: false,
      name: 'Project',
      color: Colors.blue,
      defaultPaymentType: paymentTypeNone,
      autoBreakAfter: autoBreakAfter,
      autoBreakDuration: autoBreakDuration,
    );

void main() {
  group('RecordingBreak', () {
    test('normalize clamps, sorts and merges breaks', () {
      final breaks = RecordingBreak.normalize(
        [_break(15, 0, 18, 0), _break(7, 0, 9, 0), _break(12, 0, 12, 30), _break(12, 15, 13, 0), _break(10, 0, 10, 0)],
        _t(8),
        _t(16),
      );
      expect(breaks, [_break(8, 0, 9, 0), _break(12, 0, 13, 0), _break(15, 0, 16, 0)]);
    });

    test('converter stores and reads breaks', () {
      const converter = BreakListConverter();
      expect(converter.fromSql('[]'), isEmpty);
      final breaks = [_break(12, 0, 12, 30)];
      expect(converter.fromSql(converter.toSql(breaks)), breaks);
      expect(converter.toSql(const []), '[]');
    });
  });

  group('workIntervals', () {
    test('leaves out breaks', () {
      final recording = _recording(_t(8), _t(16), breaks: [_break(12, 0, 12, 30), _break(14, 0, 14, 15)]);
      expect(recording.workIntervals(_at(20)), [
        (start: _at(8), end: _at(12)),
        (start: _at(12, 30), end: _at(14)),
        (start: _at(14, 15), end: _at(16)),
      ]);
      expect(recording.workDuration(_at(20)), const Duration(hours: 7, minutes: 15));
      expect(recording.breakDuration, const Duration(minutes: 45));
    });

    test('running recordings end now and their timer starts after the breaks', () {
      final recording = _recording(_t(8), null, breaks: [_break(9, 0, 9, 30)]);
      expect(recording.workDuration(_at(10)), const Duration(hours: 1, minutes: 30));
      expect(_at(10).difference(recording.timerStartDateTime), const Duration(hours: 1, minutes: 30));
    });
  });

  group('withAutoBreak', () {
    final project = _project(autoBreakAfter: 6 * 60, autoBreakDuration: 30);

    test('adds the break where the limit was reached', () {
      final recording = RecordingDao.withAutoBreak(_recording(_t(8), _t(16)), project);
      expect(recording.breaks, [_break(14, 0, 14, 30)]);
    });

    test('counts recorded time without existing breaks and only adds the missing break time', () {
      final recording = RecordingDao.withAutoBreak(_recording(_t(8), _t(16), breaks: [_break(10, 0, 10, 20)]), project);
      // 6h recorded at 14:20, 10 minutes are missing
      expect(recording.breaks, [_break(10, 0, 10, 20), _break(14, 20, 14, 30)]);
    });

    test('does not reduce the recorded time below the limit', () {
      final recording = RecordingDao.withAutoBreak(_recording(_t(8), _t(14, 10)), project);
      expect(recording.breaks, [_break(14, 0, 14, 10)]);
      expect(recording.workDuration(_at(20)), const Duration(hours: 6));
    });

    test('leaves short, running and sufficiently interrupted recordings and projects without the option alone', () {
      final short = _recording(_t(8), _t(14));
      expect(identical(RecordingDao.withAutoBreak(short, project), short), isTrue);
      final running = _recording(_t(8), null);
      expect(identical(RecordingDao.withAutoBreak(running, project), running), isTrue);
      final withBreak = _recording(_t(8), _t(17), breaks: [_break(12, 0, 12, 30)]);
      expect(identical(RecordingDao.withAutoBreak(withBreak, project), withBreak), isTrue);
      final other = _recording(_t(8), _t(17));
      expect(identical(RecordingDao.withAutoBreak(other, _project()), other), isTrue);
    });
  });

  group('RecordingDao', () {
    late AppDatabase database;
    late String projectHashId;

    setUp(() async {
      database = createTestDatabase();
      projectHashId = await insertTestProject(
        database,
        ProjectsCompanion.insert(
          name: 'Work',
          color: Colors.blue,
          autoBreakAfter: const Value(6 * 60),
          autoBreakDuration: const Value(30),
        ),
      );
    });

    Future<Recording> start(DateTime now, {String? description}) async {
      final id = await database.recordingDao.startRecording(projectHashId: projectHashId, description: description, now: now);
      return (await database.recordingDao.getAllRecordings()).firstWhere((r) => r.id == id);
    }

    test('continues the last recording of the day with a break', () async {
      final first = await start(_at(8), description: 'Coding');
      await database.recordingDao.stopRecording(first, _at(12));
      final continued = await start(_at(12, 30), description: 'Coding');

      expect(continued.id, first.id);
      expect(continued.endTime, isNull);
      expect(continued.breaks, [_break(12, 0, 12, 30)]);
      expect(await database.recordingDao.getAllRecordings(), hasLength(1));
    });

    test('starts a new recording if the last one differs', () async {
      final first = await start(_at(8), description: 'Coding');
      await database.recordingDao.stopRecording(first, _at(12));
      final second = await start(_at(12, 30), description: 'Meeting');
      await database.recordingDao.stopRecording(second, _at(13));
      // Only the last recording of the day is continued
      final third = await start(_at(13, 30), description: 'Coding');

      expect({first.id, second.id, third.id}, hasLength(3));
    });

    test('adds the automatic break when a recording is stopped', () async {
      final recording = await start(_at(8));
      await database.recordingDao.stopRecording(recording, _at(16));
      final stopped = (await database.recordingDao.getAllRecordings()).single;
      expect(stopped.breaks, [_break(14, 0, 14, 30)]);
    });

    test('reads recordings without breaks from older clients', () async {
      final json = _recording(_t(8), _t(9)).toJson()..remove('breaks');
      final recording = await database.recordingDao.getFromJson(json);
      expect(recording.breaks, isEmpty);
    });
  });

  test('statistics and timesheets leave out breaks', () {
    final recording = _recording(_t(8), _t(12), breaks: [_break(10, 0, 11, 0)], payment: 60);
    final stats = Statistics.compute(recordings: [recording], timeblocks: const [], from: _day, to: DateTime(2026, 10, 20), now: _at(20));
    expect(stats.total.recorded, const Duration(hours: 3));
    // A recording with breaks is still one session
    expect(stats.sessions, [const Duration(hours: 3)]);

    final timesheet = Timesheet.compute(recordings: [recording], from: _day, to: DateTime(2026, 10, 20), now: _at(20));
    expect(timesheet.entries.single.duration, const Duration(hours: 3));
    expect(timesheet.entries.single.end, _at(12));
    expect(timesheet.entries.single.amount, 180);
  });
}
