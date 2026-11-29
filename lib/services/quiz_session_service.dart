import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../logic/session_stacking.dart';
import '../models/enums.dart';
import '../models/question.dart';
import '../models/quiz_session.dart';
import '../models/session.dart';
import '../models/study_material.dart';
import '../utils/rank.dart';
import 'generation_topics.dart';
import 'material_catalog.dart';
import 'quiz_generation_service.dart';
import 'streak_service.dart';

/// Shown when generation produced zero usable questions and the
/// generation service sent no explanation of its own. Used by both the
/// Setup screen and a retake.
const kQuizNoItemsMessage =
    "Your material couldn't support any questions. Try adding another material.";

/// Shown when a retake can't proceed because at least one of the
/// session's materials was deleted since it was created.
const kQuizMaterialDeletedMessage =
    'This session cannot be retaken because its study material was deleted.';

/// Points earned per correct answer.
const int pointsPerCorrectAnswer = 4;

/// Returns the total points earned for [correctAnswers] correct answers.
int pointsForCorrectAnswers(int correctAnswers) =>
    correctAnswers * pointsPerCorrectAnswer;

/// One row in the grouped Quiz sessions list: a session group (a single
/// session, or a retake stack) paired with whether a section header
/// belongs above it.
class QuizSessionListEntry {
  QuizSessionListEntry({
    required this.group,
    required this.showHeader,
    required this.headerLabel,
  });

  /// The session, or retake stack, this row represents.
  final SessionStack<QuizSession> group;

  /// Whether a section header goes above this row.
  final bool showHeader;

  /// The header text shown above this row, when [showHeader] is true.
  final String headerLabel;
}

/// Groups sessions into in-progress and completed sections, with retake
/// chains collapsed into one stack per group, and marks which rows start a
/// new section. Used by the Quiz Sessions screen's list.
List<QuizSessionListEntry> groupQuizSessions(List<QuizSession> sessions) {
  // Group sessions into in-progress/completed stacks.
  final groups = groupSessionsIntoStacks<QuizSession>(
    sessions: sessions,
    isCompleted: (s) => s.isSessionCompleted,
    rootSessionId: (s) => s.rootSessionId,
    retakeNumber: (s) => s.retakeNumber,
    createdAt: (s) => s.createdAt,
    completedAt: (s) => s.completedAt,
  );

  final result = <QuizSessionListEntry>[];
  // Tracks the previous row's completed state, to detect a new section.
  bool? lastCompleted;
  for (final group in groups) {
    final isFirstInGroup =
        lastCompleted == null || lastCompleted != group.isCompleted;
    // Mark this row with a header when it starts a new section.
    result.add(
      QuizSessionListEntry(
        group: group,
        showHeader: isFirstInGroup,
        headerLabel: group.isCompleted ? 'COMPLETED' : 'IN PROGRESS',
      ),
    );
    lastCompleted = group.isCompleted;
  }
  return result;
}

/// Returns whether the question at [currentQuestionIndex] should be shown
/// in its read-only, already-answered state. Learning-mode only.
bool isRevealedState({required Mode mode, required Question? current}) {
  return mode == Mode.learning && current?.studentAnswer != null;
}

/// Returns the right label for the Next/Submit button, based on mode and
/// position in the session.
String nextButtonLabel({
  required Mode mode,
  required bool revealed,
  required bool isLastQuestion,
}) {
  if (mode == Mode.learning) {
    if (!revealed) return 'Submit answer';
    return isLastQuestion ? 'Finish quiz' : 'Next question';
  }
  return isLastQuestion ? 'Submit quiz' : 'Next';
}

/// Returns whether the generation service produced fewer items than the
/// student asked for.
bool generatedFewerThanRequested({
  required int requestedCount,
  required int actualCount,
}) => actualCount < requestedCount;

/// Returns whether the generation service produced more items than the
/// student asked for.
bool generatedMoreThanRequested({
  required int requestedCount,
  required int actualCount,
}) => actualCount > requestedCount;

/// A newly (or freshly re-)generated session, plus any note the generation
/// service attached, shown directly to the student rather than treated as
/// an error.
class GeneratedSessionResult {
  GeneratedSessionResult({
    required this.session,
    required this.note,
    required this.requestedCount,
    required this.questions,
  });

  /// The generated session, not yet saved to Firestore.
  final QuizSession session;

  /// A note from the generation service, if any.
  final String? note;

  /// How many questions the student originally asked for.
  final int requestedCount;

  /// The generated questions, held in memory until the caller commits
  /// them. Generation and saving are kept as separate steps, so nothing is
  /// written until the student confirms the count she was given.
  final List<Question> questions;

  /// Whether fewer questions were generated than requested.
  bool get gotFewerThanRequested => generatedFewerThanRequested(
    requestedCount: requestedCount,
    actualCount: session.numberOfQuestions,
  );

  /// Whether more questions were generated than requested.
  bool get gotMoreThanRequested => generatedMoreThanRequested(
    requestedCount: requestedCount,
    actualCount: session.numberOfQuestions,
  );
}

/// Thrown when generation produced zero usable items. [note], if present,
/// is the generation service's explanation and should be shown to the
/// student instead of a generic error.
class NoQuestionsGeneratedException implements Exception {
  NoQuestionsGeneratedException(this.note);

  /// The generation service's explanation, if any.
  final String? note;
}

/// Thrown by [QuizSessionService.retakeSession] when at least one of the
/// session's materials no longer exists in the course.
class SessionMaterialDeletedException implements Exception {}

/// Returns whether at least one of [materialIds] is missing from
/// [existingMaterialIds], meaning the material was deleted since the
/// session was created.
bool sessionHasDeletedMaterial(
  List<String> materialIds,
  Set<String> existingMaterialIds,
) => materialIds.any((id) => !existingMaterialIds.contains(id));

/// Splits [totalOperations] Firestore writes into batches of at most
/// [maxPerBatch], Firestore's hard per-batch cap of 500.
List<int> batchWriteSizes({required int totalOperations, int maxPerBatch = 500}) {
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

/// Reads and writes quiz sessions and their questions in Firestore, and
/// calls the generation service to create new ones.
class QuizSessionService {
  /// Creates the service. Each parameter can be replaced with a test
  /// double; the real service is used when one is not given.
  QuizSessionService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    QuizGenerationService? generationClient,
    MaterialCatalog? materialCatalog,
    StreakService? streakService,
  }) : _firestoreOverride = firestore,
       _authOverride = auth,
       _generationClient = generationClient ?? QuizGenerationService(),
       _materialCatalog = materialCatalog ?? CoursesMaterialCatalog(),
       _streakService = streakService ?? StreakService();

  /// A test-supplied Firestore instance; null means use the real one.
  final FirebaseFirestore? _firestoreOverride;

  /// A test-supplied Auth instance; null means use the real one.
  final FirebaseAuth? _authOverride;

  /// Calls the generation service for new questions.
  final QuizGenerationService _generationClient;

  /// Looks up a course's materials and their extracted text.
  final MaterialCatalog _materialCatalog;

  /// Records a completed session's study activity for the streak.
  final StreakService _streakService;

  // Returns the test override when given, otherwise the real service.
  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;
  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;

  /// The signed-in student's user ID, or null if nobody is signed in.
  String? get currentUid => _auth.currentUser?.uid;

  /// The signed-in student's email, or null if nobody is signed in.
  String? get currentEmail => _auth.currentUser?.email;

  /// The Firestore reference to a student's quiz sessions collection.
  CollectionReference<Map<String, dynamic>> _sessionsRef(String uid) =>
      _firestore.collection('users').doc(uid).collection('quizSessions');

  /// Builds the student-document updates for awarding [earnedPoints]:
  /// always adds the points to `totalPoints` (as an increment, so
  /// overlapping completions don't lose points), and, best effort, sets the
  /// matching `currentRank`. The displayed rank is derived from
  /// `totalPoints`, so a skipped rank write never breaks anything.
  Future<Map<String, Object?>> _pointsAndRankUpdate({
    required String uid,
    required int earnedPoints,
  }) async {
    // Always increment the student's total points.
    final updates = <String, Object?>{
      'totalPoints': FieldValue.increment(earnedPoints),
    };
    try {
      // Read the student's current total to compute the new rank.
      final snapshot = await _firestore.collection('users').doc(uid).get();
      if (snapshot.exists) {
        final currentTotal =
            (snapshot.data()?['totalPoints'] as num?)?.toInt() ?? 0;
        final newTotal = currentTotal + earnedPoints;
        updates['currentRank'] = rankForPoints(newTotal).name;
      }
    } catch (_) {
      // Skip the rank update on any failure; the points update still applies.
    }
    return updates;
  }

  /// Returns a course's study materials.
  Future<List<StudyMaterial>> fetchMaterials(String courseId) {
    return _materialCatalog.fetchMaterials(courseId);
  }

  /// Returns every quiz session for a course.
  Future<List<QuizSession>> fetchSessions(String courseId) async {
    final uid = currentUid;
    if (uid == null) return const [];
    final snap = await _sessionsRef(
      uid,
    ).where('courseId', isEqualTo: courseId).get();
    return snap.docs.map(QuizSession.fromFirestore).toList();
  }

  /// Returns one quiz session.
  Future<QuizSession> fetchSession(String sessionId) async {
    final uid = currentUid!;
    final doc = await _sessionsRef(uid).doc(sessionId).get();
    return QuizSession.fromFirestore(doc);
  }

  /// Returns every session sharing [rootSessionId]'s retake group. Used to
  /// compute the next retake's number.
  Future<List<QuizSession>> _fetchSessionsInGroup(
    String uid,
    String rootSessionId,
  ) async {
    final snap = await _sessionsRef(
      uid,
    ).where('rootSessionId', isEqualTo: rootSessionId).get();
    return snap.docs.map(QuizSession.fromFirestore).toList();
  }

  /// Returns a session's questions, in document order.
  Future<List<Question>> fetchQuestions(String sessionId) async {
    final uid = currentUid!;
    final snap = await _sessionsRef(
      uid,
    ).doc(sessionId).collection('questions').orderBy(FieldPath.documentId).get();
    return snap.docs.map(Question.fromFirestore).toList();
  }

  /// Counts how many of a session's questions already have a student
  /// answer. Used for the Sessions list's "X of N answered" label, rather
  /// than `currentQuestionIndex`, since a student can move through
  /// questions or leave one answered without pressing Next.
  Future<int> countAnsweredQuestions(String sessionId) async {
    final questions = await fetchQuestions(sessionId);
    return questions.where((q) => q.studentAnswer != null).length;
  }

  /// Generates a fresh set of questions for a brand-new session, without
  /// writing anything to Firestore yet. The caller decides whether to show
  /// a "fewer/more than requested" dialog before committing, so declining
  /// leaves no trace. See [commitLearningSession] and `submitExamSession`
  /// for the actual writes.
  ///
  /// Throws [NoQuestionsGeneratedException] if nothing usable came back.
  Future<GeneratedSessionResult> createSession({
    required String courseId,
    required List<StudyMaterial> materials,
    required List<DifficultyLevel> difficulties,
    required int count,
    required Mode mode,
    String? customPrompt,
  }) async {
    final uid = currentUid!;
    final email = currentEmail ?? '';

    // Gather each material's extracted text for the generation request.
    final generationMaterials = await Future.wait(
      materials.map(
        (m) async => GenerationMaterial(
          title: m.title,
          sourceText: await _materialCatalog.sourceTextFor(m),
        ),
      ),
    );

    // Send the request to the generation service.
    final result = await _generationClient.generateQuiz(
      count: count,
      difficulties: difficulties,
      customPrompt: customPrompt,
      materials: generationMaterials,
    );

    // Stop if nothing usable came back.
    if (result.items.isEmpty) {
      throw NoQuestionsGeneratedException(result.note);
    }

    // Reserve a session ID without writing anything to Firestore.
    final sessionRef = _sessionsRef(uid).doc();
    final session = QuizSession(
      sessionId: sessionRef.id,
      createdAt: DateTime.now(),
      difficultyLevels: difficulties,
      customPrompt: customPrompt,
      email: email,
      courseId: courseId,
      materialIds: materials.map((m) => m.materialId).toList(),
      coveredTopics: result.coveredTopics,
      numberOfQuestions: result.items.length,
      mode: mode,
    );
    final questions = _reserveQuestions(sessionRef, result.items);

    return GeneratedSessionResult(
      session: session,
      note: result.note,
      requestedCount: count,
      questions: questions,
    );
  }

  /// Saves a Learning-mode session and its questions together. Called
  /// once the student's decision on the generated count is final.
  /// Exam-mode sessions never go through this; their first write is
  /// `submitExamSession`.
  Future<void> commitLearningSession({
    required QuizSession session,
    required List<Question> questions,
  }) async {
    final uid = currentUid!;
    final sessionRef = _sessionsRef(uid).doc(session.sessionId);
    final batch = _firestore.batch();
    // Save the session document.
    batch.set(sessionRef, session.toFirestore());
    final questionsRef = sessionRef.collection('questions');
    // Save each generated question.
    for (final q in questions) {
      batch.set(questionsRef.doc(q.questionId), q.toFirestore());
    }
    await batch.commit();
  }

  /// Builds [Question]s from freshly generated items, each with a
  /// reserved (not yet written) document ID under [sessionRef]'s
  /// `questions` subcollection.
  List<Question> _reserveQuestions(
    DocumentReference<Map<String, dynamic>> sessionRef,
    List<GeneratedQuizItem> items,
  ) {
    final questionsRef = sessionRef.collection('questions');
    return [
      for (final item in items)
        Question(
          questionId: questionsRef.doc().id,
          questionText: item.questionText,
          correctAnswer: item.correctAnswer,
          explanation: item.explanation,
          sourceLocation: item.sourceLocation,
          options: item.options,
          sessionId: sessionRef.id,
        ),
    ];
  }

  /// Saves the student's pick for one question. Does not advance
  /// `currentQuestionIndex`; that only moves on an explicit Next/Previous.
  Future<void> submitAnswer({
    required String sessionId,
    required String questionId,
    required String answer,
  }) async {
    final uid = currentUid!;
    await _sessionsRef(
      uid,
    ).doc(sessionId).collection('questions').doc(questionId).update({
      'studentAnswer': answer,
    });
  }

  /// Moves the session to [index]. Learning mode only ever advances by
  /// one; Exam mode also allows moving back.
  Future<void> setCurrentQuestionIndex({
    required String sessionId,
    required int index,
  }) async {
    final uid = currentUid!;
    await _sessionsRef(uid).doc(sessionId).update({
      'currentQuestionIndex': index,
    });
  }

  /// Marks a session completed: scores it from its stored answers,
  /// credits points and rank to the student, and records today's study
  /// activity for the streak.
  Future<QuizSession> completeSession(String sessionId) async {
    final uid = currentUid!;
    // Score the session from its questions' stored answers.
    final questions = await fetchQuestions(sessionId);
    final correct = questions.where((q) => q.isCorrect == true).length;
    final incorrect = questions.length - correct;
    final earnedPoints = pointsForCorrectAnswers(correct);
    final now = DateTime.now();

    // Save the completed result on the session.
    await _sessionsRef(uid).doc(sessionId).update({
      'isSessionCompleted': true,
      'completedAt': Timestamp.fromDate(now),
      'correctAnswers': correct,
      'incorrectAnswers': incorrect,
      'earnedPoints': earnedPoints,
    });
    // Credit points and, best effort, the new rank.
    final studentUpdates = await _pointsAndRankUpdate(
      uid: uid,
      earnedPoints: earnedPoints,
    );
    await _firestore.collection('users').doc(uid).update(studentUpdates);
    // Record today's study activity for the streak.
    await _streakService.recordStudyActivity(uid: uid, activityDate: now);

    return fetchSession(sessionId);
  }

  /// Saves an Exam-mode session for the first and only time, already
  /// completed, together with its final question docs, in one batch.
  /// Exam sessions are never partially saved before this, so there is
  /// nothing to resume if the student leaves earlier.
  Future<QuizSession> submitExamSession({
    required QuizSession draftSession,
    required List<Question> answeredQuestions,
  }) async {
    final uid = currentUid!;
    final sessionRef = _sessionsRef(uid).doc(draftSession.sessionId);

    // Score the session from the student's answers.
    final correct = answeredQuestions.where((q) => q.isCorrect == true).length;
    final incorrect = answeredQuestions.length - correct;
    final earnedPoints = pointsForCorrectAnswers(correct);
    final now = DateTime.now();

    // Build the completed session.
    final completed = QuizSession(
      sessionId: draftSession.sessionId,
      createdAt: draftSession.createdAt,
      completedAt: now,
      earnedPoints: earnedPoints,
      isSessionCompleted: true,
      difficultyLevels: draftSession.difficultyLevels,
      customPrompt: draftSession.customPrompt,
      email: draftSession.email,
      courseId: draftSession.courseId,
      materialIds: draftSession.materialIds,
      rootSessionId: draftSession.rootSessionId,
      retakeNumber: draftSession.retakeNumber,
      retakeOfSessionId: draftSession.retakeOfSessionId,
      coveredTopics: draftSession.coveredTopics,
      numberOfQuestions: answeredQuestions.length,
      mode: Mode.exam,
      correctAnswers: correct,
      incorrectAnswers: incorrect,
      currentQuestionIndex: answeredQuestions.isEmpty
          ? 0
          : answeredQuestions.length - 1,
    );

    final batch = _firestore.batch();
    // Save the session and all of its answered questions together.
    batch.set(sessionRef, completed.toFirestore());
    final questionsRef = sessionRef.collection('questions');
    for (final q in answeredQuestions) {
      batch.set(questionsRef.doc(q.questionId), q.toFirestore());
    }
    await batch.commit();

    // Credit points and, best effort, the new rank.
    final studentUpdates = await _pointsAndRankUpdate(
      uid: uid,
      earnedPoints: earnedPoints,
    );
    await _firestore.collection('users').doc(uid).update(studentUpdates);
    // Record today's study activity for the streak.
    await _streakService.recordStudyActivity(uid: uid, activityDate: now);

    return completed;
  }

  /// Generates and, for Learning mode, saves a brand-new session as a
  /// retake of [sessionId]. The source session and its questions are
  /// never touched. The new session shares the source's retake group and
  /// gets the next retake number in it.
  Future<GeneratedSessionResult> retakeSession(String sessionId) async {
    final uid = currentUid!;
    final existing = await fetchSession(sessionId);

    // Load the course's current materials.
    final allMaterials = await _materialCatalog.fetchMaterials(
      existing.courseId,
    );
    final materials = allMaterials
        .where((m) => existing.materialIds.contains(m.materialId))
        .toList();

    // Stop here, before generating anything, if a material was deleted.
    if (sessionHasDeletedMaterial(
      existing.materialIds,
      allMaterials.map((m) => m.materialId).toSet(),
    )) {
      throw SessionMaterialDeletedException();
    }

    // Gather each material's extracted text for the generation request.
    final generationMaterials = await Future.wait(
      materials.map(
        (m) async => GenerationMaterial(
          title: m.title,
          sourceText: await _materialCatalog.sourceTextFor(m),
        ),
      ),
    );

    // Use only this session's own covered topics, not the whole retake group's.
    final previousTopics = buildPreviousTopics(existing.coveredTopics);

    // Send the retake request to the generation service.
    final result = await _generationClient.generateQuiz(
      count: existing.numberOfQuestions,
      difficulties: existing.difficultyLevels,
      customPrompt: existing.customPrompt,
      materials: generationMaterials,
      isRetake: true,
      previousTopics: previousTopics,
    );

    // Stop if nothing usable came back.
    if (result.items.isEmpty) {
      throw NoQuestionsGeneratedException(result.note);
    }

    // Work out the next retake number in the source session's group.
    final group = await _fetchSessionsInGroup(uid, existing.rootSessionId);
    final retakeNumber = nextRetakeNumber(group.map((s) => s.retakeNumber));

    // Reserve a session ID without writing anything to Firestore.
    final sessionRef = _sessionsRef(uid).doc();
    final fresh = QuizSession(
      sessionId: sessionRef.id,
      createdAt: DateTime.now(),
      difficultyLevels: existing.difficultyLevels,
      customPrompt: existing.customPrompt,
      email: existing.email,
      courseId: existing.courseId,
      materialIds: existing.materialIds,
      rootSessionId: existing.rootSessionId,
      retakeNumber: retakeNumber,
      retakeOfSessionId: existing.sessionId,
      coveredTopics: result.coveredTopics,
      numberOfQuestions: result.items.length,
      mode: existing.mode,
      currentQuestionIndex: 0,
    );
    final questions = _reserveQuestions(sessionRef, result.items);

    // Return the retake unsaved for Exam mode; the final Submit saves it.
    if (existing.mode == Mode.exam) {
      return GeneratedSessionResult(
        session: fresh,
        note: result.note,
        requestedCount: existing.numberOfQuestions,
        questions: questions,
      );
    }

    // Save the new session and its questions in batches of at most 500.
    final writes = <void Function(WriteBatch batch)>[
      (batch) => batch.set(sessionRef, fresh.toFirestore()),
      for (final q in questions)
        (batch) => batch.set(
          sessionRef.collection('questions').doc(q.questionId),
          q.toFirestore(),
        ),
    ];
    // Tracks how many writes have already been committed.
    var start = 0;
    for (final size in batchWriteSizes(totalOperations: writes.length)) {
      final batch = _firestore.batch();
      for (final write in writes.skip(start).take(size)) {
        write(batch);
      }
      await batch.commit();
      start += size;
    }

    return GeneratedSessionResult(
      session: fresh,
      note: result.note,
      requestedCount: existing.numberOfQuestions,
      questions: questions,
    );
  }

  /// Deletes a session and all of its questions.
  Future<void> deleteSession(String sessionId) async {
    final uid = currentUid!;
    final sessionRef = _sessionsRef(uid).doc(sessionId);
    final questions = await sessionRef.collection('questions').get();
    final batch = _firestore.batch();
    for (final doc in questions.docs) {
      batch.delete(doc.reference);
    }
    batch.delete(sessionRef);
    await batch.commit();
  }
}
