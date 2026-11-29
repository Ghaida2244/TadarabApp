import 'package:cloud_firestore/cloud_firestore.dart';

import 'session.dart';

/// A flashcard study session. Stored at users/{uid}/flashcardSessions/{sessionId}.
class FlashcardSession extends Session {
  /// Builds a flashcard session from its fields.
  FlashcardSession({
    required super.sessionId,
    required super.createdAt,
    super.completedAt,
    super.earnedPoints,
    super.isSessionCompleted,
    required super.difficultyLevels,
    super.customPrompt,
    required super.email,
    required super.courseId,
    required super.materialIds,
    super.rootSessionId,
    super.retakeNumber,
    super.retakeOfSessionId,
    super.coveredTopics,
    this.numberOfFlashcards = 0,
    required this.materialTitles,
    this.currentFlashcardIndex = 0,
    this.needsReviewCount = 0,
    this.knownCount = 0,
  });

  /// Total number of flashcards generated for this session.
  final int numberOfFlashcards;

  /// Titles of every selected material, in selection order, shown on the
  /// Sessions list badge without needing a materials re-fetch.
  final List<String> materialTitles;

  /// Index of the flashcard the student is currently on (for resuming).
  final int currentFlashcardIndex;

  /// Count of flashcards marked "Needs Review".
  final int needsReviewCount;

  /// Count of flashcards marked "I Know It".
  final int knownCount;

  /// Builds a flashcard session from a Firestore document.
  factory FlashcardSession.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data()!;
    // Read the shared session fields first.
    final shared = SessionFields.fromMap(data, sessionId: doc.id);
    return FlashcardSession(
      sessionId: doc.id,
      createdAt: shared.createdAt,
      completedAt: shared.completedAt,
      earnedPoints: shared.earnedPoints,
      isSessionCompleted: shared.isSessionCompleted,
      difficultyLevels: shared.difficultyLevels,
      customPrompt: shared.customPrompt,
      email: shared.email,
      courseId: shared.courseId,
      materialIds: shared.materialIds,
      rootSessionId: shared.rootSessionId,
      retakeNumber: shared.retakeNumber,
      retakeOfSessionId: shared.retakeOfSessionId,
      coveredTopics: shared.coveredTopics,
      numberOfFlashcards: (data['numberOfFlashcards'] as num?)?.toInt() ?? 0,
      materialTitles: List<String>.from(
        data['materialTitles'] as List? ?? const [],
      ),
      currentFlashcardIndex:
          (data['currentFlashcardIndex'] as num?)?.toInt() ?? 0,
      needsReviewCount: (data['needsReviewCount'] as num?)?.toInt() ?? 0,
      knownCount: (data['knownCount'] as num?)?.toInt() ?? 0,
    );
  }

  /// Returns this session's fields as a map ready to save to Firestore.
  Map<String, dynamic> toFirestore() {
    return {
      // Fields shared with every other session type.
      ...sharedFieldsToFirestore(),
      'numberOfFlashcards': numberOfFlashcards,
      'materialTitles': materialTitles,
      'currentFlashcardIndex': currentFlashcardIndex,
      'needsReviewCount': needsReviewCount,
      'knownCount': knownCount,
    };
  }
}
