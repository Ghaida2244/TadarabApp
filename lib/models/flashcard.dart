import 'package:cloud_firestore/cloud_firestore.dart';

import 'enums.dart';

/// A single flashcard. Stored at
/// users/{uid}/flashcardSessions/{sessionId}/flashcards/{flashcardId}.
class Flashcard {
  /// Builds a flashcard from its fields.
  Flashcard({
    required this.flashcardId,
    required this.frontText,
    required this.backText,
    required this.reviewStatus,
    required this.sourceLocation,
    required this.sessionId,
    required this.cardIndex,
  });

  /// Firestore document ID.
  final String flashcardId;

  /// Text shown on the front of the card.
  final String frontText;

  /// Text revealed on the back of the card.
  final String backText;

  /// Whether the student has marked this "I Know It" or "Needs Review".
  /// Null until rated for the first time, and reset to null by a retake.
  final ReviewStatus? reviewStatus;

  /// Excerpt/location in the source material this flashcard was grounded in.
  final String sourceLocation;

  /// Owning flashcard session's ID (foreign key to FlashcardSession).
  final String sessionId;

  /// This card's position within its session's deck. Needed because
  /// Firestore does not preserve document insertion order, but Resume
  /// and Retake each need a specific, independently-settable order.
  final int cardIndex;

  /// Builds a flashcard from a Firestore document.
  factory Flashcard.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data()!;
    return Flashcard(
      flashcardId: doc.id,
      frontText: data['frontText'] as String,
      backText: data['backText'] as String,
      // Convert the stored review status text to its enum value, if set.
      reviewStatus: (data['reviewStatus'] as String?) == null
          ? null
          : ReviewStatusJson.fromJson(data['reviewStatus'] as String),
      sourceLocation: data['sourceLocation'] as String,
      sessionId: data['sessionId'] as String,
      cardIndex: (data['cardIndex'] as num?)?.toInt() ?? 0,
    );
  }

  /// Returns this flashcard's fields as a map ready to save to Firestore.
  Map<String, dynamic> toFirestore() {
    return {
      'frontText': frontText,
      'backText': backText,
      'reviewStatus': reviewStatus?.toJson(),
      'sourceLocation': sourceLocation,
      'sessionId': sessionId,
      'cardIndex': cardIndex,
    };
  }

  /// Returns a copy with a new review status and/or card index.
  /// [reviewStatus] is passed as a function so it can also be set to null.
  Flashcard copyWith({ReviewStatus? Function()? reviewStatus, int? cardIndex}) {
    return Flashcard(
      flashcardId: flashcardId,
      frontText: frontText,
      backText: backText,
      // Apply the new review status if given, otherwise keep the current one.
      reviewStatus: reviewStatus == null ? this.reviewStatus : reviewStatus(),
      sourceLocation: sourceLocation,
      sessionId: sessionId,
      // Apply the new card index if given, otherwise keep the current one.
      cardIndex: cardIndex ?? this.cardIndex,
    );
  }
}
