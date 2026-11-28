import '../../../models/flashcard_session.dart';

/// Points awarded per flashcard marked "I Know It".
const kPointsPerKnownFlashcard = 2;

/// Returns the points earned from a session's known-card count. Computed
/// and saved once, at completion; never recomputed afterward.
int calculateEarnedPoints({required int knownCount}) {
  assert(knownCount >= 0, 'knownCount cannot be negative');
  return knownCount * kPointsPerKnownFlashcard;
}

/// Clamps a stored flashcard index into the valid range before Resume
/// opens the Flip Deck, so a corrupted or stale index can't point past
/// the end of the deck.
int resumeIndexFor({required int currentFlashcardIndex, required int total}) {
  if (total <= 0) return 0;
  if (currentFlashcardIndex < 0) return 0;
  if (currentFlashcardIndex > total - 1) return total - 1;
  return currentFlashcardIndex;
}

/// What a retake gives back to the UI: how many cards were requested and
/// actually generated, a note from the generation service if it sent
/// one, and the id of the brand-new session the retake created.
typedef RetakeOutcome = ({
  int requestedCount,
  int actualCount,
  String? note,
  String newSessionId,
});

/// A retake's card-write plan for its new session, given how many cards
/// it already had and how many the generation service generated.
typedef RetakeCardWritePlan = ({int overwriteCount, int addCount, int deleteCount});

/// Returns how many cards a retake should overwrite, add, and delete.
RetakeCardWritePlan planRetakeCardWrites({
  required int existingCount,
  required int newCount,
}) {
  assert(existingCount >= 0, 'existingCount cannot be negative');
  assert(newCount >= 0, 'newCount cannot be negative');
  // Overwrite as many existing cards as the smaller of the two counts.
  final overwriteCount = existingCount < newCount ? existingCount : newCount;
  return (
    overwriteCount: overwriteCount,
    addCount: newCount - overwriteCount,
    deleteCount: existingCount - overwriteCount,
  );
}

/// Splits [totalOperations] Firestore writes into batches of at most
/// [maxPerBatch], Firestore's hard per-batch cap of 500.
List<int> batchSizes({required int totalOperations, int maxPerBatch = 500}) {
  assert(totalOperations >= 0, 'totalOperations cannot be negative');
  assert(maxPerBatch > 0, 'maxPerBatch must be positive');
  final sizes = <int>[];
  // Tracks how many operations are left to split into batches.
  var remaining = totalOperations;
  while (remaining > 0) {
    final size = remaining < maxPerBatch ? remaining : maxPerBatch;
    sizes.add(size);
    remaining -= size;
  }
  return sizes;
}

/// Returns a course's flashcard sessions sorted newest first. Kept as a
/// pure function rather than a Firestore order-by, so sorting needs no
/// composite index and is directly unit-testable.
List<FlashcardSession> sortSessionsNewestFirst(
  List<FlashcardSession> sessions,
) {
  return List<FlashcardSession>.from(sessions)
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
}

/// Returns the delete-session dialog's body text, which differs for a
/// completed vs. an in-progress session.
String deleteSessionBody({
  required bool isCompleted,
  required int knownCount,
  required int needsReviewCount,
}) {
  if (isCompleted) {
    return "Its counts and review list will go with it. This can't be undone.";
  }
  final marked = knownCount + needsReviewCount;
  return "You will lose the $marked cards already marked. This can't be undone.";
}
