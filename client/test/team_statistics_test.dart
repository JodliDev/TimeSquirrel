import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/wall_time.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/statistics/team_statistics.dart';

const _ownUserId = 1;
const _otherUserId = 2;
final _day = DateTime(2026, 10, 19);

Recording _recording(int id, String projectHashId, int startHour, int endHour, {required bool isTeam, int? userId}) {
  return Recording(
    id: id,
    lastChange: DateTime(2026),
    syncIdHash: 'recording$id',
    userId: userId,
    isTeam: isTeam,
    needsUpload: false,
    projectHashId: projectHashId,
    date: _day,
    startTime: WallTime(hour: startHour, minute: 0),
    endTime: WallTime(hour: endHour, minute: 0),
    paymentType: paymentTypeNone,
    breaks: const [],
  );
}

Timeblock _block(int id, String projectHashId, int startHour, int endHour, {required bool isTeam}) {
  return Timeblock(
    id: id,
    lastChange: DateTime(2026),
    syncIdHash: 'block$id',
    isTeam: isTeam,
    needsUpload: false,
    description: '',
    date: _day,
    startTime: TimeOfDay(hour: startHour, minute: 0),
    endTime: TimeOfDay(hour: endHour, minute: 0),
    recurrence: recurrenceNone,
    projectHashId: projectHashId,
    exceptionDates: const [],
    hasFloatingNotification: false,
  );
}

void main() {
  group('TeamStatistics.compute', () {
    late TeamStatistics stats;

    setUp(() {
      stats = TeamStatistics.compute(
        recordings: [
          // Own team recording that was not synced yet: no userId
          _recording(1, 'team', 9, 11, isTeam: true),
          _recording(2, 'team', 13, 14, isTeam: true, userId: _otherUserId),
          _recording(3, 'other', 14, 16, isTeam: true, userId: _otherUserId),
          // Personal recordings are never part of the team statistics
          _recording(4, 'private', 8, 12, isTeam: false, userId: _ownUserId),
        ],
        timeblocks: [
          _block(1, 'team', 9, 12, isTeam: true),
          _block(2, 'private', 12, 18, isTeam: false),
        ],
        ownUserId: _ownUserId,
        from: _day,
        to: addDays(_day, 1),
        now: addDays(_day, 1),
      );
    });

    test('attributes recordings to their members and ignores personal entries', () {
      expect(stats.perMember.keys, unorderedEquals([_ownUserId, _otherUserId]));
      expect(stats.total.total.recorded, const Duration(hours: 5));
      expect(stats.recordedBy(_ownUserId, stats.from, stats.to), const Duration(hours: 2));
      expect(stats.recordedBy(_otherUserId, stats.from, stats.to), const Duration(hours: 3));
      expect(stats.recordedBy(_otherUserId, stats.from, stats.to, 'other'), const Duration(hours: 2));
      expect(stats.total.byProject.containsKey('private'), false);
    });

    test('team timeblocks are the plan of the whole team and of every member', () {
      expect(stats.total.total.planned, const Duration(hours: 3));
      final own = stats.perMember[_ownUserId]!.total;
      final other = stats.perMember[_otherUserId]!.total;
      expect(own.planned, const Duration(hours: 3));
      expect(own.adherence, closeTo(2 / 3, 0.001));
      expect(other.planned, const Duration(hours: 3));
      expect(other.adherence, 0);
      expect(other.unplannedShare, 1);
    });

    test('only members with recorded time are active', () {
      expect(stats.activeMembers, unorderedEquals([_ownUserId, _otherUserId]));
    });
  });
}
