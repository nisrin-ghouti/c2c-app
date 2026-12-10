import 'package:c2c/features/points/domain/entities/leaderboard_entry.dart';
import 'package:c2c/features/points/domain/entities/my_monthly_rank.dart';
import 'package:c2c/features/points/domain/hidden_monthly_champions.dart';
import 'package:flutter_test/flutter_test.dart';

LeaderboardEntry _entry({
  required String id,
  required String name,
  required int rank,
  int points = 10,
}) {
  return LeaderboardEntry(
    userId: id,
    fullName: name,
    avatarHue: 200,
    points: points,
    rank: rank,
  );
}

void main() {
  test('hides Nisrin by id and by name, then closes the rank gap', () {
    final board = leaderboardWithoutHiddenStaff([
      _entry(
        id: '10e4673c-4c62-41ac-b5aa-c6e15819b332',
        name: 'Admin',
        rank: 1,
        points: 40,
      ),
      _entry(id: 'student-a', name: 'Alice', rank: 2, points: 30),
      _entry(id: 'student-b', name: 'Nisrin Ghouti', rank: 3, points: 20),
      _entry(id: 'student-c', name: 'Bob', rank: 4, points: 10),
    ]);

    expect(board.map((e) => e.fullName).toList(), ['Alice', 'Bob']);
    expect(board.map((e) => e.rank).toList(), [1, 2]);
  });

  test('ranks run 1, 2, 3 with the highest score first, including zeros', () {
    final board = leaderboardWithoutHiddenStaff([
      _entry(id: 'zero-b', name: 'Bea', rank: 1, points: 0),
      _entry(id: 'mid', name: 'Cara', rank: 1, points: 12),
      _entry(id: 'zero-a', name: 'Avi', rank: 1, points: 0),
      _entry(id: 'top', name: 'Dana', rank: 1, points: 40),
      _entry(id: 'tied', name: 'Eden', rank: 1, points: 40),
    ]);

    expect(board.map((e) => e.fullName).toList(), [
      'Dana',
      'Eden',
      'Cara',
      'Avi',
      'Bea',
    ]);
    expect(board.map((e) => e.rank).toList(), [1, 2, 3, 4, 5]);
  });

  test('admin display name Nisrin . stays off the public board', () {
    final board = leaderboardWithoutHiddenStaff([
      _entry(
        id: '10e4673c-4c62-41ac-b5aa-c6e15819b332',
        name: 'Nisrin .',
        rank: 1,
        points: 0,
      ),
      _entry(id: 'student-a', name: 'Alice', rank: 2, points: 0),
    ]);

    expect(board.map((e) => e.fullName).toList(), ['Alice']);
    expect(board.single.rank, 1);
  });

  test('a hidden viewer stays off the public board and keeps a personal rank', () {
    final raw = [
      _entry(id: 'student-a', name: 'Alice', rank: 1, points: 0),
      _entry(
        id: 'c8b6004d-782c-431c-b717-6dbde75a6bc6',
        name: 'Nisrin Ghouti',
        rank: 1,
        points: 0,
      ),
      _entry(id: 'student-b', name: 'Bob', rank: 1, points: 10),
    ];

    final publicBoard = leaderboardWithoutHiddenStaff(raw);
    final personalBoard = leaderboardWithoutHiddenStaff(
      raw,
      keepUserId: 'c8b6004d-782c-431c-b717-6dbde75a6bc6',
    );

    expect(publicBoard.map((e) => e.fullName).toList(), ['Bob', 'Alice']);
    expect(
      personalBoard.map((e) => e.fullName).toList(),
      ['Bob', 'Alice', 'Nisrin Ghouti'],
    );
    expect(personalBoard.last.rank, 3);
    expect(personalBoard.last.points, 0);
  });

  test('a hidden viewer at zero still names the student just ahead', () {
    final rank = hiddenViewerRank(
      points: 0,
      fullName: 'Nisrin Ghouti',
      leaderboard: [
        _entry(id: 'student-a', name: 'Alice', rank: 1, points: 0),
        _entry(id: 'student-b', name: 'Bob', rank: 2, points: 0),
      ],
    );

    expect(rank.rank, 3);
    expect(rank.aboveName, 'Bob');
    expect(rank.gap, 0);
  });

  test('a hidden viewer in the lead has nobody to pass', () {
    final rank = hiddenViewerRank(
      points: 10,
      fullName: 'Nisrin Ghouti',
      leaderboard: [
        _entry(id: 'student-a', name: 'Alice', rank: 1, points: 4),
      ],
    );

    expect(rank.rank, 1);
    expect(rank.aboveName, isNull);
    expect(rank.gap, isNull);
  });

  test(
    'a student below a hidden account moves up, and the gap names the next person',
    () {
      final raw = [
        _entry(id: 'student-a', name: 'Alice', rank: 1, points: 50),
        _entry(
          id: 'c8b6004d-782c-431c-b717-6dbde75a6bc6',
          name: 'Someone',
          rank: 2,
          points: 40,
        ),
        _entry(id: 'student-c', name: 'Bob', rank: 3, points: 15),
      ];

      final rank = myRankWithoutHiddenStaff(
        const MyMonthlyRank(
          status: MyMonthlyRankStatus.ranked,
          rank: 3,
          points: 15,
          aboveName: 'Someone',
          gap: 25,
        ),
        raw,
      );

      expect(rank.rank, 2);
      expect(rank.aboveName, 'Alice');
      expect(rank.gap, 35);
    },
  );
}
