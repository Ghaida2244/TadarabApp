/// The three Performance Summary message tiers, shared by Quiz and
/// Flashcards so both features show identical text and thresholds.
enum PerformanceTier { excellent, nice, needsWork }

/// Picks the tier from the exact ratio of [numerator] to [denominator]:
/// 80% or higher is excellent, 50% up to 80% is nice, and anything below
/// that, including a zero denominator, is needs work.
PerformanceTier performanceTierFor({
  required int numerator,
  required int denominator,
}) {
  assert(numerator >= 0, 'numerator cannot be negative');
  assert(denominator >= 0, 'denominator cannot be negative');
  // Guard against dividing by zero.
  if (denominator == 0) return PerformanceTier.needsWork;
  final ratio = numerator / denominator;
  if (ratio >= 0.80) return PerformanceTier.excellent;
  if (ratio >= 0.50) return PerformanceTier.nice;
  return PerformanceTier.needsWork;
}

/// Returns the motivational text for [tier], identical wording for both
/// the Quiz and Flashcards performance summary screens.
String performanceTierMessage(PerformanceTier tier) {
  switch (tier) {
    case PerformanceTier.excellent:
      return 'Excellent work! You nailed it. You should be proud of this one.';
    case PerformanceTier.nice:
      return "Nice progress! You're close, keep it up.";
    case PerformanceTier.needsWork:
      return "This one needs more work before it clicks. You'll get there.";
  }
}
