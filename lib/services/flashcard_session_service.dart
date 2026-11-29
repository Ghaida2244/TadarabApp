import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;

import '../features/flashcards/logic/flashcard_logic.dart';
import '../models/enums.dart';
import '../models/flashcard.dart';
import '../models/flashcard_session.dart';
import '../models/session.dart';
import '../models/study_material.dart';
import '../utils/error_messages.dart';
import '../utils/rank.dart';
import 'flashcard_generation_service.dart';
import 'generation_topics.dart';
import 'streak_service.dart';

/// Shown when a retake produces zero usable cards and the generation
/// service gave no reason of its own.
const kFlashcardNoItemsMessage =
    "Your material couldn't support any flashcards. Try adding another material.";


/// Shown when a retake can't proceed because at least one of the
/// session's materials was deleted since it (or its most recent retake)
/// was created. Quiz uses the same wording
/// (`kQuizMaterialDeletedMessage` in quiz_session_service.dart).
const kFlashcardMaterialDeletedMessage =
    'This session cannot be retaken because its study material was deleted.';

/// A student-safe flashcard-feature failure, thrown instead of a raw
/// exception from any Firestore write or generation call.
class FlashcardFailure implements Exception {
  FlashcardFailure(this.message);

  /// The message shown to the student for this failure.
  final String message;

  @override
  String toString() => message;
}

/// Reads and writes flashcard sessions and cards in Firestore for one student
/// and one course, and calls the generation service to create new cards.
class FlashcardSessionService {
  /// Creates the service for one student and one course. Every parameter
  /// below [uid] and [courseId] can be replaced with a test double; when
  /// left out, the real Firestore, HTTP client, token source, and endpoint
  /// are used instead.
  FlashcardSessionService({
    required this.uid,
    required this.courseId,
    // A test-supplied Firestore instance. Defaults to the real
    // FirebaseFirestore.instance when not given.
    FirebaseFirestore? firestore,
    // A test-supplied HTTP client for the generation call. Defaults to a
    // real http.Client when not given.
    http.Client? httpClient,
    // A test-supplied function that returns the student's sign-in token.
    // Defaults to the real Firebase Auth token when not given.
    Future<String?> Function()? idTokenProvider,
    // A test-supplied generation service address. Defaults to the real
    // generation service endpoint when not given.
    Uri? endpoint,
    // A test-supplied streak service. Defaults to a real StreakService
    // when not given.
    StreakService? streakService,
    // A test-supplied generation service. Defaults to a real
    // FlashcardGenerationService built from the parameters above when not
    // given.
    FlashcardGenerationService? generationService,
  }) : _firestoreOverride = firestore,
       _streakService = streakService ?? StreakService() {
    // Built in the constructor body, not the initializer list above,
    // because it needs fetchMaterials, an instance method that is not
    // available until the instance itself exists.
    _generationService =
        generationService ??
        FlashcardGenerationService(
          fetchMaterials: fetchMaterials,
          httpClient: httpClient,
          idTokenProvider: idTokenProvider,
          endpoint: endpoint,
        );
  }

  /// The signed-in student's user ID.
  final String uid;

  /// The course this service's sessions and materials belong to.
  final String courseId;

  /// A test-supplied Firestore instance; null means use the real one.
  final FirebaseFirestore? _firestoreOverride;

  /// Records a day of study activity once a session completes.
  final StreakService _streakService;

  /// Calls the generation service to create new flashcards. Built with
  /// this class's own [fetchMaterials], so there is one source for that
  /// Firestore read.
  late final FlashcardGenerationService _generationService;

  // Returns the test override when given, otherwise the real Firestore.
  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;

  // This student's own document, the root of all their data.
  DocumentReference<Map<String, dynamic>> get _studentDoc =>
      _firestore.collection('users').doc(uid);

  // The current course's materials collection, under this student.
  CollectionReference<Map<String, dynamic>> get _materialsRef => _studentDoc
      .collection('courses')
      .doc(courseId)
      .collection('materials');

  // This student's flashcard sessions collection, across all courses.
  CollectionReference<Map<String, dynamic>> get _sessionsRef =>
      _studentDoc.collection('flashcardSessions');

  // One session's flashcards sub-collection.
  CollectionReference<Map<String, dynamic>> _cardsRef(String sessionId) =>
      _sessionsRef.doc(sessionId).collection('flashcards');

  /// Builds the student-doc fields to update for awarding [earnedPoints]:
  /// `totalPoints` always, plus `currentRank` only on a best-effort basis.
  /// The displayed rank is always worked out from `totalPoints` directly,
  /// so a failed `currentRank` update never blocks completing the session.
  Future<Map<String, Object?>> _pointsAndRankUpdate(int earnedPoints) async {
    final updates = <String, Object?>{
      'totalPoints': FieldValue.increment(earnedPoints),
    };
    try {
      // Read the student's current total points before adding to it.
      final snapshot = await _studentDoc.get();
      if (snapshot.exists) {
        // Treat a missing or non-number field as 0 points so far.
        final currentTotal =
            (snapshot.data()?['totalPoints'] as num?)?.toInt() ?? 0;
        // The total points this session's points will bring the student to.
        final newTotal = currentTotal + earnedPoints;
        // Store the rank name that matches the new total.
        updates['currentRank'] = rankForPoints(newTotal).name;
      }
    } catch (_) {
      // Skip the rank update on any failure; points are still returned.
    }
    return updates;
  }

  /// Turns a Firestore error into one of the two student-safe messages.
  String _messageFor(FirebaseException e) {
    if (e.code == 'unavailable' || e.code == 'network-request-failed') {
      return kNetworkFailureMessage;
    }
    return kGenericFailureMessage;
  }

  /// Gets the current course's materials, for the Setup screen's
  /// multi-select.
  Future<List<StudyMaterial>> fetchMaterials() async {
    try {
      final snap = await _materialsRef.get();
      return snap.docs.map(StudyMaterial.fromFirestore).toList();
    } on FirebaseException catch (e) {
      throw FlashcardFailure(_messageFor(e));
    }
  }

  /// Streams all of this course's flashcard sessions, newest first.
  /// Sorting happens in Dart, not in the Firestore query, since an
  /// `orderBy` combined with the course filter would need a composite
  /// index that does not exist.
  Stream<List<FlashcardSession>> watchSessions() {
    return _sessionsRef
        .where('courseId', isEqualTo: courseId)
        .snapshots()
        .map(
          (snap) => sortSessionsNewestFirst(
            snap.docs.map(FlashcardSession.fromFirestore).toList(),
          ),
        );
  }

  /// Calls the generation service for new flashcard items. Kept as a
  /// passthrough here so a caller that already holds one
  /// [FlashcardSessionService] for the whole feature does not need a
  /// second object just for generation.
  Future<FlashcardGenerationResult> generateFlashcards({
    required List<String> materialIds,
    required List<DifficultyLevel> difficulties,
    required int count,
    String? customPrompt,
    bool isRetake = false,
    List<String> previousTopics = const [],
  }) {
    return _generationService.generateFlashcards(
      materialIds: materialIds,
      difficulties: difficulties,
      count: count,
      customPrompt: customPrompt,
      isRetake: isRetake,
      previousTopics: previousTopics,
    );
  }

  /// Creates a new session document and one card document per generated
  /// item, in the order [items] was received in. Returns the new session's ID.
  Future<String> createSession({
    required String email,
    required List<String> materialIds,
    required List<String> materialTitles,
    required List<DifficultyLevel> difficultyLevels,
    String? customPrompt,
    required List<FlashcardGenerationItem> items,
    List<String> coveredTopics = const [],
  }) async {
    // Reserve the new session's document ID.
    final sessionRef = _sessionsRef.doc();
    final session = FlashcardSession(
      sessionId: sessionRef.id,
      createdAt: DateTime.now(),
      difficultyLevels: difficultyLevels,
      customPrompt: customPrompt,
      email: email,
      courseId: courseId,
      materialIds: materialIds,
      materialTitles: materialTitles,
      numberOfFlashcards: items.length,
      coveredTopics: coveredTopics,
    );
    try {
      // Save the session and every one of its cards in one batch.
      final batch = _firestore.batch();
      batch.set(sessionRef, session.toFirestore());
      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        final cardRef = _cardsRef(sessionRef.id).doc();
        final card = Flashcard(
          flashcardId: cardRef.id,
          frontText: item.frontText,
          backText: item.backText,
          reviewStatus: null,
          sourceLocation: item.sourceLocation,
          sessionId: sessionRef.id,
          cardIndex: i,
        );
        batch.set(cardRef, card.toFirestore());
      }
      await batch.commit();
      return sessionRef.id;
    } on FirebaseException catch (e) {
      throw FlashcardFailure(_messageFor(e));
    }
  }

  /// Gets one session's full document.
  Future<FlashcardSession> fetchSession(String sessionId) async {
    try {
      final doc = await _sessionsRef.doc(sessionId).get();
      return FlashcardSession.fromFirestore(doc);
    } on FirebaseException catch (e) {
      throw FlashcardFailure(_messageFor(e));
    }
  }

  /// Gets every session that shares the given retake group: the original
  /// plus every retake made from it so far.
  Future<List<FlashcardSession>> _fetchSessionsInGroup(
    String rootSessionId,
  ) async {
    final snap = await _sessionsRef
        .where('rootSessionId', isEqualTo: rootSessionId)
        .get();
    return snap.docs.map(FlashcardSession.fromFirestore).toList();
  }

  /// Gets a session's flashcards in their saved order.
  Future<List<Flashcard>> fetchFlashcards(String sessionId) async {
    try {
      final snap = await _cardsRef(sessionId).orderBy('cardIndex').get();
      return snap.docs.map(Flashcard.fromFirestore).toList();
    } on FirebaseException catch (e) {
      throw FlashcardFailure(_messageFor(e));
    }
  }

  /// Saves a rating tap on a card that is not the session's last one: the
  /// card's review status and the session's running counts and index. Sets
  /// absolute values, not increments, so a retry after a failed write is
  /// safe to repeat.
  Future<void> markFlashcard({
    required String sessionId,
    required String flashcardId,
    required ReviewStatus status,
    required int currentFlashcardIndex,
    required int knownCount,
    required int needsReviewCount,
  }) async {
    try {
      // Save the card's rating and the session's running counts together.
      final batch = _firestore.batch();
      batch.update(_cardsRef(sessionId).doc(flashcardId), {
        'reviewStatus': status.toJson(),
      });
      batch.update(_sessionsRef.doc(sessionId), {
        'currentFlashcardIndex': currentFlashcardIndex,
        'knownCount': knownCount,
        'needsReviewCount': needsReviewCount,
      });
      await batch.commit();
    } on FirebaseException catch (e) {
      throw FlashcardFailure(_messageFor(e));
    }
  }

  /// Saves a rating of the session's last card, marks the session completed,
  /// awards points and updates the rank, and records today's study activity for the streak.
  Future<void> completeSession({
    required String sessionId,
    required String flashcardId,
    required ReviewStatus status,
    required int finalIndex,
    required int knownCount,
    required int needsReviewCount,
    required DateTime completedAt,
  }) async {
    // Turn the known-card count into earned points.
    final earnedPoints = calculateEarnedPoints(knownCount: knownCount);
    try {
      // Work out the points and rank fields to add to this same batch.
      final studentUpdates = await _pointsAndRankUpdate(earnedPoints);
      // Save the card, the session, and the student's points together in one batch.
      final batch = _firestore.batch();
      // Save the student's rating of the last card (Know It or Needs Review).
      batch.update(_cardsRef(sessionId).doc(flashcardId), {
        'reviewStatus': status.toJson(),
      });
      // Save the final state of the session: the counts, completion, time, and points.
      batch.update(_sessionsRef.doc(sessionId), {
        'currentFlashcardIndex': finalIndex,
        'knownCount': knownCount,
        'needsReviewCount': needsReviewCount,
        'isSessionCompleted': true,
        'completedAt': Timestamp.fromDate(completedAt),
        'earnedPoints': earnedPoints,
      });
      // Save the student's new total points and rank.
      batch.update(_studentDoc, studentUpdates);
      // Write all three updates at once.
      await batch.commit();
      // Record today as a day of study activity for the streak.
      await _streakService.recordStudyActivity(
        uid: uid,
        activityDate: completedAt,
      );
    } on FirebaseException catch (e) {
      // Show a clear error message if saving fails.
      throw FlashcardFailure(_messageFor(e));
    }
  }

  /// Retakes a session: generates a brand-new set of cards with the given settings,
  /// then creates a brand-new session document for the result in the same retake group.
  /// The source session and its existing cards are never changed or deleted.
  /// Nothing is written unless generation succeeds with at least one card; a failure 
  /// of any kind leaves every existing session unchanged.
  Future<RetakeOutcome> retake({
    required String sessionId,
    required List<String> materialIds,
    required List<DifficultyLevel> difficulties,
    required int count,
    String? customPrompt,
  }) async {
    // Read the source session for its covered topics and settings.
    final source = await fetchSession(sessionId);
    final previousTopics = buildPreviousTopics(source.coveredTopics);

    // Generate the new cards with the same retake topics avoided.
    final result = await _generationService.generateFlashcards(
      materialIds: materialIds,
      difficulties: difficulties,
      count: count,
      customPrompt: customPrompt,
      isRetake: true,
      previousTopics: previousTopics,
    );

    // Stop if generation produced no usable cards.
    if (result.items.isEmpty) {
      throw FlashcardFailure(result.note ?? kFlashcardNoItemsMessage);
    }

    // Find the next retake number within the source's retake group.
    final group = await _fetchSessionsInGroup(source.rootSessionId);
    final retakeNumber = nextRetakeNumber(group.map((s) => s.retakeNumber));

    final newSessionRef = _sessionsRef.doc();
    final newSession = FlashcardSession(
      sessionId: newSessionRef.id,
      createdAt: DateTime.now(),
      difficultyLevels: difficulties,
      customPrompt: customPrompt,
      email: source.email,
      courseId: courseId,
      materialIds: materialIds,
      materialTitles: source.materialTitles,
      rootSessionId: source.rootSessionId,
      retakeNumber: retakeNumber,
      retakeOfSessionId: source.sessionId,
      coveredTopics: result.coveredTopics,
      numberOfFlashcards: result.items.length,
    );

    // A new session always starts with zero existing cards, so every
    // generated item is a card to add, none to overwrite.
    final plan = planRetakeCardWrites(existingCount: 0, newCount: result.items.length);
    // Confirm the assumption above actually holds.
    assert(plan.overwriteCount == 0 && plan.addCount == result.items.length);
    final newCardsCollection = _cardsRef(newSessionRef.id);

    // Every write this retake needs: the new session, then every new card.
    final writes = <void Function(WriteBatch batch)>[
      (batch) => batch.set(newSessionRef, newSession.toFirestore()),
      for (var i = 0; i < result.items.length; i++)
        (batch) {
          final item = result.items[i];
          final docRef = newCardsCollection.doc();
          batch.set(
            docRef,
            Flashcard(
              flashcardId: docRef.id,
              frontText: item.frontText,
              backText: item.backText,
              reviewStatus: null,
              sourceLocation: item.sourceLocation,
              sessionId: newSessionRef.id,
              cardIndex: i,
            ).toFirestore(),
          );
        },
    ];

    try {
      // Commit the writes in Firestore-safe batches of at most 500.
      var start = 0;
      for (final size in batchSizes(totalOperations: writes.length)) {
        final batch = _firestore.batch();
        for (final write in writes.skip(start).take(size)) {
          write(batch);
        }
        await batch.commit();
        // Move past the writes just committed, to the next batch's start.
        start += size;
      }
    } on FirebaseException catch (e) {
      throw FlashcardFailure(_messageFor(e));
    }

    return (
      requestedCount: result.requestedCount,
      actualCount: result.items.length,
      note: result.note,
      newSessionId: newSessionRef.id,
    );
  }

  /// Deletes a session and every one of its flashcards.
  Future<void> deleteSession({required String sessionId}) async {
    try {
      // Read all the session's cards so each one can be deleted too.
      final cardsSnap = await _cardsRef(sessionId).get();
      final batch = _firestore.batch();
      for (final doc in cardsSnap.docs) {
        batch.delete(doc.reference);
      }
      batch.delete(_sessionsRef.doc(sessionId));
      await batch.commit();
    } on FirebaseException catch (e) {
      throw FlashcardFailure(_messageFor(e));
    }
  }
}
