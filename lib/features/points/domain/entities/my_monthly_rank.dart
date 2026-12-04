/// `get_my_monthly_rank`'s result — the viewer's own position in this
/// month's ranking, plus what's needed to catch the person just above them.
enum MyMonthlyRankStatus {
  /// The viewer has a rank this month.
  ranked,

  /// The viewer is not on the student board (signed out, or not a student).
  unranked,
}

class MyMonthlyRank {
  const MyMonthlyRank({
    required this.status,
    this.rank,
    this.points,
    this.aboveName,
    this.gap,
  });

  final MyMonthlyRankStatus status;
  final int? rank;
  final int? points;
  final String? aboveName;
  final int? gap;
}
