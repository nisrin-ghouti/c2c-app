import 'entities/champions_announcement.dart';
import 'entities/leaderboard_entry.dart';
import 'entities/my_monthly_rank.dart';

/// Staff accounts that also use the student app. They stay visible everywhere
/// else; Monthly Champions is the student ranking, so these accounts are
/// omitted from that board only.
const hiddenMonthlyChampionIds = <String>{
  // Admin account.
  '10e4673c-4c62-41ac-b5aa-c6e15819b332',
  // Student account for the same person.
  'c8b6004d-782c-431c-b717-6dbde75a6bc6',
};

const _hiddenMonthlyChampionNames = <String>{
  'nisrin ghouti',
  'nesrin gouti',
  'nesrin ghouti',
  'nisrin gouti',
  'nisrin',
  'nesrin',
};

bool isHiddenMonthlyChampion({
  required String userId,
  required String fullName,
}) {
  if (hiddenMonthlyChampionIds.contains(userId)) return true;
  final name = _normalizeName(fullName);
  if (_hiddenMonthlyChampionNames.contains(name)) return true;
  // "Nisrin ." and similar punctuation-only suffixes.
  final letters = name.replaceAll(RegExp(r'[^a-z]'), '');
  return letters == 'nisrin' || letters == 'nesrin';
}

/// Drops hidden accounts and numbers everyone who remains 1, 2, 3…
/// Highest score is 1, the next score is 2, and students still at zero keep
/// the following numbers. Name breaks a tie so the column never repeats a
/// place. The podium, not this column, is what stays limited to scores above
/// zero.
///
/// [keepUserId] stays in this numbering even when that account is hidden, so
/// the signed-in student can still see their own rank and score.
List<LeaderboardEntry> leaderboardWithoutHiddenStaff(
  List<LeaderboardEntry> entries, {
  String? keepUserId,
}) {
  final visible =
      [
        for (final entry in entries)
          if (entry.userId == keepUserId ||
              !isHiddenMonthlyChampion(
                userId: entry.userId,
                fullName: entry.fullName,
              ))
            entry,
      ]..sort((a, b) {
        final byPoints = b.points.compareTo(a.points);
        if (byPoints != 0) return byPoints;
        return _normalizeName(a.fullName).compareTo(_normalizeName(b.fullName));
      });

  return [
    for (var i = 0; i < visible.length; i++)
      LeaderboardEntry(
        userId: visible[i].userId,
        fullName: visible[i].fullName,
        avatarHue: visible[i].avatarHue,
        avatarUrl: visible[i].avatarUrl,
        points: visible[i].points,
        rank: i + 1,
      ),
  ];
}

/// Own score for an account kept off the public board.
/// [leaderboard] is the visible board, already sorted highest score first.
/// [rank] is the place she would hold if inserted into that board. The public
/// list and podium are not renumbered.
/// The subtitle names the student just ahead, including a tie on points.
MyMonthlyRank hiddenViewerRank({
  required int points,
  required String fullName,
  required List<LeaderboardEntry> leaderboard,
}) {
  final name = _normalizeName(fullName);
  LeaderboardEntry? above;
  var aheadCount = 0;
  for (final entry in leaderboard) {
    final byPoints = entry.points.compareTo(points);
    final ahead =
        byPoints > 0 ||
        (byPoints == 0 && _normalizeName(entry.fullName).compareTo(name) < 0);
    if (!ahead) break;
    above = entry;
    aheadCount++;
  }
  return MyMonthlyRank(
    status: MyMonthlyRankStatus.ranked,
    rank: aheadCount + 1,
    points: points,
    aboveName: above?.fullName,
    gap: above == null ? null : above.points - points,
  );
}

/// Shifts the viewer's own rank by the same gap, and replaces a "person
/// above you" line that would have named a hidden account.
MyMonthlyRank myRankWithoutHiddenStaff(
  MyMonthlyRank rank,
  List<LeaderboardEntry> raw,
) {
  if (rank.status != MyMonthlyRankStatus.ranked || rank.rank == null) {
    return rank;
  }
  final hidden = [
    for (final entry in raw)
      if (isHiddenMonthlyChampion(
        userId: entry.userId,
        fullName: entry.fullName,
      ))
        entry,
  ];
  if (hidden.isEmpty) return rank;

  final shift = hidden.where((entry) => entry.rank < rank.rank!).length;
  final aboveName = rank.aboveName;
  final aboveIsHidden =
      aboveName != null &&
      raw.any(
        (entry) =>
            _normalizeName(entry.fullName) == _normalizeName(aboveName) &&
            isHiddenMonthlyChampion(
              userId: entry.userId,
              fullName: entry.fullName,
            ),
      );

  LeaderboardEntry? above;
  if (aboveIsHidden) {
    for (final entry in raw) {
      if (isHiddenMonthlyChampion(
        userId: entry.userId,
        fullName: entry.fullName,
      )) {
        continue;
      }
      if (entry.rank >= rank.rank!) continue;
      if (above == null || entry.rank > above.rank) above = entry;
    }
  }

  final points = rank.points;
  return MyMonthlyRank(
    status: rank.status,
    rank: rank.rank! - shift,
    points: points,
    aboveName: aboveIsHidden ? above?.fullName : aboveName,
    gap: aboveIsHidden
        ? (above == null || points == null ? null : above.points - points)
        : rank.gap,
  );
}

/// Same omission for last month's public top-3 popup. Prize amounts stay on
/// the person who earned them; only the displayed place closes up.
List<ChampionResult> championResultsWithoutHiddenStaff(
  List<ChampionResult> results,
) {
  final hiddenRanks = [
    for (final result in results)
      if (isHiddenMonthlyChampion(
        userId: result.userId,
        fullName: result.fullName,
      ))
        result.rank,
  ];
  if (hiddenRanks.isEmpty) return results;
  return [
    for (final result in results)
      if (!isHiddenMonthlyChampion(
        userId: result.userId,
        fullName: result.fullName,
      ))
        ChampionResult(
          rank: rankAfterHiding(result.rank, hiddenRanks),
          userId: result.userId,
          fullName: result.fullName,
          avatarHue: result.avatarHue,
          avatarUrl: result.avatarUrl,
          points: result.points,
          bonus: result.bonus,
        ),
  ];
}

int rankAfterHiding(int rank, Iterable<int> hiddenRanks) {
  var shift = 0;
  for (final hidden in hiddenRanks) {
    if (hidden < rank) shift++;
  }
  final next = rank - shift;
  return next < 1 ? 1 : next;
}

String _normalizeName(String name) =>
    name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
