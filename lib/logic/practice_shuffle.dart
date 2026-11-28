import 'dart:math';

import '../models/flashcard.dart';
import '../models/question.dart';

// Shuffle logic shared by Quiz's "Practice Now" and Flashcards' "Review
// Now". Writes nothing to Firestore, and takes [Random] as a parameter
// so a test can pass a seeded one.

/// Shuffles [options] into a new order, guaranteeing [correctAnswer]
/// lands somewhere other than its original spot, whenever there are at
/// least 2 options. Matches [correctAnswer] by its text, not by index,
/// so reordering is always safe. Never loops: one shuffle, then one
/// swap only if needed.
List<String> shuffleOptionsAwayFromOriginalPosition({
  required List<String> options,
  required String correctAnswer,
  Random? random,
}) {
  // Return the options unchanged when there is nothing to shuffle.
  if (options.length < 2) return List<String>.from(options);
  final originalIndex = options.indexOf(correctAnswer);
  // Shuffle once.
  final shuffled = List<String>.from(options)..shuffle(random ?? Random());
  if (originalIndex == -1) return shuffled;
  final newIndex = shuffled.indexOf(correctAnswer);
  if (newIndex != originalIndex) return shuffled;
  // Swap the correct answer into a different slot when it landed back
  // where it started.
  final swapWith = newIndex == 0 ? 1 : 0;
  final temp = shuffled[swapWith];
  shuffled[swapWith] = shuffled[newIndex];
  shuffled[newIndex] = temp;
  return shuffled;
}

/// Shuffles [questions] into a new order and reshuffles each one's own
/// options. Used for a fresh Practice Now round. Every other field stays
/// unchanged.
List<Question> shuffleQuestionsForPractice(
  List<Question> questions, {
  Random? random,
}) {
  final effectiveRandom = random ?? Random();
  final shuffled = List<Question>.from(questions)..shuffle(effectiveRandom);
  return [
    for (final q in shuffled)
      q.copyWith(
        options: shuffleOptionsAwayFromOriginalPosition(
          options: q.options,
          correctAnswer: q.correctAnswer,
          random: effectiveRandom,
        ),
      ),
  ];
}

/// Shuffles [flashcards] into a new order for a Review Now pass. A plain
/// order shuffle, since a flashcard has no correct option to guard.
List<Flashcard> shuffleFlashcardsForReview(
  List<Flashcard> flashcards, {
  Random? random,
}) {
  return List<Flashcard>.from(flashcards)..shuffle(random ?? Random());
}
