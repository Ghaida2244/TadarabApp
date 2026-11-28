import 'package:cloud_firestore/cloud_firestore.dart';

import 'enums.dart';

/// Shared fields for a study session (quiz or flashcard). Not a Firestore
/// collection of its own — QuizSession and FlashcardSession each store these
/// fields directly on their own documents (users/{uid}/quizSessions/... and
/// users/{uid}/flashcardSessions/...), per the Firestore schema in CLAUDE.md.
///
/// SessionMaterial (session-to-material) is likewise not a separate
/// collection: [materialIds] holds that relationship as a plain list.
abstract class Session {
  /// Builds a session's shared fields. Defaults [rootSessionId] to
  /// [sessionId] when not given, which is correct for a brand-new
  /// original session.
  Session({
    required this.sessionId,
    required this.createdAt,
    this.completedAt,
    this.earnedPoints = 0,
    this.isSessionCompleted = false,
    required this.difficultyLevels,
    this.customPrompt,
    required this.email,
    required this.courseId,
    required this.materialIds,
    String? rootSessionId,
    this.retakeNumber = 0,
    this.retakeOfSessionId,
    this.coveredTopics = const [],
  }) : rootSessionId = rootSessionId ?? sessionId,
       assert(
         difficultyLevels.isNotEmpty,
         'difficultyLevels must have at least one entry',
       );

  /// Firestore document ID.
  final String sessionId;

  /// When the session was created.
  final DateTime createdAt;

  /// When the session was completed; null while still in progress.
  final DateTime? completedAt;

  /// Points earned in this session.
  final int earnedPoints;

  /// Whether the session has been completed.
  final bool isSessionCompleted;

  /// Difficulty/difficulties requested for this session's generated content.
  final List<DifficultyLevel> difficultyLevels;

  /// Optional custom prompt supplied by the student for generation.
  final String? customPrompt;

  /// Owning student's email (foreign key to Student).
  final String email;

  /// Course this session's materials belong to (foreign key to Course).
  final String courseId;

  /// IDs of the StudyMaterial documents this session was generated from.
  final List<String> materialIds;

  /// The original session's own id. Every retake of it, and the original
  /// itself, shares this value, so they can be grouped together.
  final String rootSessionId;

  /// 0 for the original session, 1/2/3/... for each successive retake of
  /// it — see [sessionRetakeLabel].
  final int retakeNumber;

  /// The session this one was retaken from; null for an original session.
  final String? retakeOfSessionId;

  /// Topics the generation service reported this session's content
  /// actually covered, sent back as `previousTopics` on a future retake.
  /// Empty for a session generated before this field existed.
  final List<String> coveredTopics;

  /// Shared fields common to both QuizSession and FlashcardSession documents.
  /// Subclasses spread this into their own toFirestore() map.
  Map<String, dynamic> sharedFieldsToFirestore() {
    return {
      // Timestamps and completion state.
      'createdAt': Timestamp.fromDate(createdAt),
      'completedAt': completedAt == null
          ? null
          : Timestamp.fromDate(completedAt!),
      'earnedPoints': earnedPoints,
      'isSessionCompleted': isSessionCompleted,
      // Generation settings.
      'difficultyLevels': difficultyLevels.map((d) => d.toJson()).toList(),
      'customPrompt': customPrompt,
      // Ownership and source materials.
      'email': email,
      'courseId': courseId,
      'materialIds': materialIds,
      // Retake-chain fields.
      'rootSessionId': rootSessionId,
      'retakeNumber': retakeNumber,
      'retakeOfSessionId': retakeOfSessionId,
      'coveredTopics': coveredTopics,
    };
  }
}

/// Returns "Original" for the first session in a retake chain, or
/// "Retake N" for a session retaken from it. Use [sessionCardRetakeLabel]
/// to decide whether a card should show this at all.
String sessionRetakeLabel(int retakeNumber) =>
    retakeNumber == 0 ? 'Original' : 'Retake $retakeNumber';

/// Returns the retake-chain label to show on [session]'s card, given the
/// other sessions currently loaded in [sessionsInList], or null to show
/// no label at all. A retake always shows its label; an original shows
/// "Original" only if one of its retakes is also in the loaded list.
String? sessionCardRetakeLabel(
  Session session,
  Iterable<Session> sessionsInList,
) {
  // A retake always shows its own label.
  if (session.retakeNumber > 0) return sessionRetakeLabel(session.retakeNumber);
  // An original shows "Original" only if a retake of it is also loaded.
  final hasRetakes = sessionsInList.any(
    (s) =>
        s.sessionId != session.sessionId &&
        s.rootSessionId == session.sessionId,
  );
  return hasRetakes ? 'Original' : null;
}

/// Returns the retake number a brand-new retake of this group should use:
/// one more than the highest already present in
/// [existingRetakeNumbersInGroup].
int nextRetakeNumber(Iterable<int> existingRetakeNumbersInGroup) {
  // Tracks the highest retake number seen so far.
  var highest = 0;
  for (final n in existingRetakeNumbersInGroup) {
    if (n > highest) highest = n;
  }
  return highest + 1;
}

/// Holds the fields shared by every Session subtype, read out of a
/// Firestore document.
class SessionFields {
  /// Builds the shared fields from already-read values.
  SessionFields({
    required this.createdAt,
    required this.completedAt,
    required this.earnedPoints,
    required this.isSessionCompleted,
    required this.difficultyLevels,
    required this.customPrompt,
    required this.email,
    required this.courseId,
    required this.materialIds,
    required this.rootSessionId,
    required this.retakeNumber,
    required this.retakeOfSessionId,
    required this.coveredTopics,
  });

  /// When the session was created.
  final DateTime createdAt;

  /// When the session was completed; null while still in progress.
  final DateTime? completedAt;

  /// Points earned in this session.
  final int earnedPoints;

  /// Whether the session has been completed.
  final bool isSessionCompleted;

  /// Difficulty/difficulties requested for this session's generated content.
  final List<DifficultyLevel> difficultyLevels;

  /// Optional custom prompt supplied by the student for generation.
  final String? customPrompt;

  /// Owning student's email.
  final String email;

  /// Course this session's materials belong to.
  final String courseId;

  /// IDs of the materials this session was generated from.
  final List<String> materialIds;

  /// The original session's own id, shared by it and every retake of it.
  final String rootSessionId;

  /// 0 for the original session, 1/2/3... for each successive retake.
  final int retakeNumber;

  /// The session this one was retaken from; null for an original session.
  final String? retakeOfSessionId;

  /// Topics this session's generated content actually covered.
  final List<String> coveredTopics;

  /// Builds the shared fields by reading them out of a Firestore
  /// document's data. [sessionId] is the document's own id, used to
  /// default [rootSessionId] when a document predates that field.
  factory SessionFields.fromMap(Map<String, dynamic> data, {required String sessionId}) {
    return SessionFields(
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      completedAt: (data['completedAt'] as Timestamp?)?.toDate(),
      earnedPoints: (data['earnedPoints'] as num?)?.toInt() ?? 0,
      isSessionCompleted: data['isSessionCompleted'] as bool? ?? false,
      difficultyLevels: _readDifficultyLevels(data),
      customPrompt: data['customPrompt'] as String?,
      email: data['email'] as String,
      courseId: data['courseId'] as String,
      materialIds: List<String>.from(data['materialIds'] as List? ?? const []),
      rootSessionId: data['rootSessionId'] as String? ?? sessionId,
      retakeNumber: (data['retakeNumber'] as num?)?.toInt() ?? 0,
      retakeOfSessionId: data['retakeOfSessionId'] as String?,
      coveredTopics: _readCoveredTopics(data),
    );
  }
}

/// Reads `coveredTopics` from a session document. Returns an empty list
/// for a document that predates this field, or whose value isn't usable.
List<String> _readCoveredTopics(Map<String, dynamic> data) {
  final raw = data['coveredTopics'];
  if (raw is! List) return const [];
  return raw.whereType<String>().toList();
}

/// The default difficulty used when a session's stored difficulty can't
/// be read, matching the Setup screen's own default selection.
const List<DifficultyLevel> _fallbackDifficultyLevels = [DifficultyLevel.medium];

/// Reads `difficultyLevels` from a session document. Falls back to
/// [_fallbackDifficultyLevels] instead of throwing when the field is
/// missing, empty, or holds a value that no longer matches a
/// [DifficultyLevel].
List<DifficultyLevel> _readDifficultyLevels(Map<String, dynamic> data) {
  final raw = data['difficultyLevels'] as List?;
  // Fall back when the field is missing or empty.
  if (raw == null || raw.isEmpty) return _fallbackDifficultyLevels;
  try {
    final parsed = raw
        .map((v) => DifficultyLevelJson.fromJson(v as String))
        .toList();
    return parsed.isEmpty ? _fallbackDifficultyLevels : parsed;
  } catch (_) {
    // Fall back when a stored value no longer matches a known level.
    return _fallbackDifficultyLevels;
  }
}
