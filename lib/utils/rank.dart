import 'package:flutter/material.dart';

/// The student's rank ladder: ten tiers earned purely by total points.
/// Lives in `lib/utils/` rather than inside the Profile feature, since
/// Home, Quiz and Flashcards all derive a rank too. Rank colors sit here
/// rather than in the shared theme, since they are rank data, not a
/// theme role.
///
/// `Student.currentRank` is kept in sync: `QuizSessionService` and
/// `FlashcardSessionService` write it alongside every points increment,
/// each reading the student's current total first since
/// `FieldValue.increment` never reveals the result. If that write ever
/// fails or is skipped, every screen still derives the rank fresh from
/// `totalPoints` through [rankForPoints], so the displayed rank is never
/// actually wrong for long.
@immutable
class Rank {
  /// Builds one rank tier from its fields.
  const Rank({
    required this.name,
    required this.minPoints,
    required this.maxPoints,
    required this.color,
    required this.tier,
  });

  /// Full rank name as the SRS writes it, e.g. "Beginner Learner".
  final String name;

  /// Lowest point total that earns this rank.
  final int minPoints;

  /// Highest point total still inside this rank, or null for the unbounded
  /// top rank.
  final int? maxPoints;

  /// The rank's identifying colour, from the design's `TIERS` table.
  final Color color;

  /// 1-based position in the ladder, so the UI can print "3 / 10".
  final int tier;

  /// The name without the trailing " Learner", for the Profile summary
  /// card where the full name doesn't fit — the design shows "Beginner"
  /// there and "Beginner Learner" on the progress card.
  String get shortName =>
      name.endsWith(' Learner') ? name.substring(0, name.length - 8) : name;

  /// True for the top rank, which has no ceiling and no next rank.
  bool get isTop => maxPoints == null;

  /// "0 – 99 pts", or "7,000+ pts" for the top rank.
  String get rangeLabel => isTop
      ? '${_thousands(minPoints)}+ pts'
      : '${_thousands(minPoints)} – ${_thousands(maxPoints!)} pts';
}

/// Returns [value] with thousands grouped by commas, e.g. 1450 -> "1,450".
String _thousands(int value) {
  final digits = value.abs().toString();
  final buffer = StringBuffer(value < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

/// The ten ranks, lowest first, contiguous: each rank's minimum is one
/// more than the previous rank's maximum, so no total can fall between
/// two ranks.
const List<Rank> kRanks = [
  Rank(
    name: 'Beginner Learner',
    minPoints: 0,
    maxPoints: 99,
    color: Color(0xFF9AA0C4),
    tier: 1,
  ),
  Rank(
    name: 'Active Learner',
    minPoints: 100,
    maxPoints: 299,
    color: Color(0xFF16A34A),
    tier: 2,
  ),
  Rank(
    name: 'Focused Learner',
    minPoints: 300,
    maxPoints: 699,
    color: Color(0xFF0EA5A5),
    tier: 3,
  ),
  Rank(
    name: 'Rising Learner',
    minPoints: 700,
    maxPoints: 1199,
    color: Color(0xFF2563EB),
    tier: 4,
  ),
  Rank(
    name: 'Skilled Learner',
    minPoints: 1200,
    maxPoints: 1799,
    color: Color(0xFF6D28D9),
    tier: 5,
  ),
  Rank(
    name: 'Advanced Learner',
    minPoints: 1800,
    maxPoints: 2599,
    color: Color(0xFFC026D3),
    tier: 6,
  ),
  Rank(
    name: 'Proficient Learner',
    minPoints: 2600,
    maxPoints: 3599,
    color: Color(0xFFF5A524),
    tier: 7,
  ),
  Rank(
    name: 'Expert Learner',
    minPoints: 3600,
    maxPoints: 4999,
    color: Color(0xFFEA580C),
    tier: 8,
  ),
  Rank(
    name: 'Elite Learner',
    minPoints: 5000,
    maxPoints: 6999,
    color: Color(0xFFE31B23),
    tier: 9,
  ),
  Rank(
    name: 'Master Learner',
    minPoints: 7000,
    maxPoints: null,
    color: Color(0xFF0B0F5B),
    tier: 10,
  ),
];

/// Returns the rank [points] earns. A null or negative total resolves
/// to the first rank rather than throwing, so a missing number renders
/// as the lowest rank instead of an error.
Rank rankForPoints(int? points) {
  final total = (points ?? 0) < 0 ? 0 : (points ?? 0);
  // Walk down so the unbounded top rank is matched by its minimum alone.
  for (var i = kRanks.length - 1; i >= 0; i--) {
    if (total >= kRanks[i].minPoints) return kRanks[i];
  }
  return kRanks.first;
}

/// Returns the rank above [rank], or null when it is already the top one.
Rank? nextRankAfter(Rank rank) {
  final index = kRanks.indexOf(rank);
  if (index < 0 || index >= kRanks.length - 1) return null;
  return kRanks[index + 1];
}

/// Returns how many points [points] still needs to reach the next rank,
/// or null at the top rank. Never negative.
int? pointsToNextRank(int? points) {
  final total = (points ?? 0) < 0 ? 0 : (points ?? 0);
  final next = nextRankAfter(rankForPoints(total));
  if (next == null) return null;
  final remaining = next.minPoints - total;
  return remaining < 0 ? 0 : remaining;
}

/// Returns how far [points] has travelled through its own rank, from
/// 0.0 to 1.0. The top rank has no span to measure, so it always reads
/// as full.
double progressWithinRank(int? points) {
  final total = (points ?? 0) < 0 ? 0 : (points ?? 0);
  final rank = rankForPoints(total);
  if (rank.isTop) return 1;
  final span = rank.maxPoints! - rank.minPoints;
  if (span <= 0) return 1;
  final through = (total - rank.minPoints) / span;
  return through.clamp(0.0, 1.0);
}

/// Returns [points] formatted with thousands separators.
String formatPoints(int? points) => _thousands((points ?? 0) < 0 ? 0 : points ?? 0);
