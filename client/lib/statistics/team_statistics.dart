import '../database/database.dart';
import 'statistics.dart';

/// The team member a team recording belongs to. Recordings that were not synced yet have no userId and belong to the
/// user with [ownUserId].
int memberOf(Recording recording, int ownUserId) => recording.userId ?? ownUserId;

/// Statistics of the team entries (see [SyncableTable.isTeam]) between [from] (inclusive) and [to] (exclusive).
/// Personal entries are never included, even if they are visible to this user.
///
/// Timeblocks have no assignee, so all team timeblocks are the shared plan of the team: they count as planned time of
/// the whole team in [total] and of every single member in [perMember].
class TeamStatistics {
  final DateTime from;
  final DateTime to;

  /// All team recordings compared to all team timeblocks.
  final Statistics total;

  /// The team recordings of each member compared to all team timeblocks. Members without recordings are missing.
  final Map<int, Statistics> perMember;

  TeamStatistics._(this.from, this.to, this.total, this.perMember);

  factory TeamStatistics.compute({
    required List<Recording> recordings,
    required List<Timeblock> timeblocks,
    required int ownUserId,
    required DateTime from,
    required DateTime to,
    DateTime? now,
  }) {
    final teamRecordings = recordings.where((recording) => recording.isTeam).toList();
    final teamTimeblocks = timeblocks.where((timeblock) => timeblock.isTeam).toList();
    Statistics compute(List<Recording> recordings) =>
        Statistics.compute(recordings: recordings, timeblocks: teamTimeblocks, from: from, to: to, now: now);

    final byMember = <int, List<Recording>>{};
    for (final recording in teamRecordings) {
      byMember.putIfAbsent(memberOf(recording, ownUserId), () => []).add(recording);
    }
    final total = compute(teamRecordings);
    return TeamStatistics._(
      total.from,
      total.to,
      total,
      {for (final MapEntry(key: userId, value: recordings) in byMember.entries) userId: compute(recordings)},
    );
  }

  /// Members with recorded time in the range.
  Iterable<int> get activeMembers =>
      perMember.entries.where((entry) => entry.value.total.recorded > Duration.zero).map((entry) => entry.key);

  /// Recorded time of [userId] between [from] (inclusive) and [to] (exclusive), optionally only of [projectHashId].
  Duration recordedBy(int userId, DateTime from, DateTime to, [String? projectHashId]) =>
      perMember[userId]?.totalBetween(from, to, projectHashId).recorded ?? Duration.zero;
}
