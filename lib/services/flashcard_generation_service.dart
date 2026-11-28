import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/enums.dart';
import '../models/study_material.dart';
import 'auth_service.dart';
import 'generation_topics.dart';

/// Thrown by [FlashcardGenerationService.generateFlashcards] when the
/// generation service cannot be reached at all. Kept separate from
/// [WorkerResponseException] so the Setup screen can show a different
/// message for a true network failure.
class WorkerUnreachableException implements Exception {}

/// Thrown by [FlashcardGenerationService.generateFlashcards] when the
/// generation service responded, but not with a usable success.
class WorkerResponseException implements Exception {
  WorkerResponseException(this.statusCode, this.body);

  /// The generation service's response status code.
  final int statusCode;

  /// The generation service's raw response body, if any.
  final Map<String, dynamic>? body;
}

/// Thrown by [FlashcardGenerationService.generateFlashcards] on a retake
/// when at least one of the session's materials no longer exists.
class SessionMaterialDeletedException implements Exception {}

/// Returns whether at least one of [materialIds] is missing from
/// [existingMaterialIds], meaning the material was deleted since the
/// session was created.
bool sessionHasDeletedMaterial(
  List<String> materialIds,
  Set<String> existingMaterialIds,
) => materialIds.any((id) => !existingMaterialIds.contains(id));

/// One generated flashcard: front, back, source location, and difficulty.
class FlashcardGenerationItem {
  FlashcardGenerationItem({
    required this.frontText,
    required this.backText,
    required this.sourceLocation,
    required this.difficulty,
  });

  /// The flashcard's front text.
  final String frontText;

  /// The flashcard's back text.
  final String backText;

  /// Where in the material this card came from.
  final String sourceLocation;

  /// This card's difficulty level.
  final DifficultyLevel difficulty;

  /// Builds one flashcard item from the generation service's raw JSON.
  factory FlashcardGenerationItem.fromJson(Map<String, dynamic> json) {
    return FlashcardGenerationItem(
      frontText: json['frontText'] as String,
      backText: json['backText'] as String,
      sourceLocation: json['sourceLocation'] as String,
      difficulty: DifficultyLevelJson.fromJson(json['difficulty'] as String),
    );
  }
}

/// The generation service's successful response for a flashcard request:
/// the generated items, plus a note for the student and the topics this
/// batch actually covered.
class FlashcardGenerationResult {
  FlashcardGenerationResult({
    required this.items,
    required this.requestedCount,
    this.note,
    this.coveredTopics = const [],
  });

  /// The generated flashcards.
  final List<FlashcardGenerationItem> items;

  /// How many cards the caller originally asked for.
  final int requestedCount;

  /// A note from the generation service, shown directly to the student
  /// rather than treated as an error.
  final String? note;

  /// Topics this batch actually covered, stored on the session so a
  /// future retake can send them back as `previousTopics`.
  final List<String> coveredTopics;
}

/// Calls the generation service's flashcard endpoint to turn selected
/// materials and settings into AI-generated flashcards. Takes its
/// materials fetch as an injected function, rather than owning one, so
/// [FlashcardSessionService] stays the one source of a course's materials.
class FlashcardGenerationService {
  /// Creates the service. [fetchMaterials] is required; the other
  /// parameters can be replaced during testing.
  FlashcardGenerationService({
    required this.fetchMaterials,
    http.Client? httpClient,
    Future<String?> Function()? idTokenProvider,
    Uri? endpoint,
  }) : _httpClient = httpClient ?? http.Client(),
       _idTokenProvider = idTokenProvider ?? AuthService().getIdToken,
       _endpoint =
           endpoint ??
           Uri.parse('https://tadarab-ai-worker.tadarab.workers.dev/generate');

  /// Resolves the current course's materials. Injected from
  /// [FlashcardSessionService] so there's one source for that read.
  final Future<List<StudyMaterial>> Function() fetchMaterials;

  /// The HTTP client used to call the generation service.
  final http.Client _httpClient;

  /// Resolves the signed-in student's ID token for the request's
  /// Authorization header.
  final Future<String?> Function() _idTokenProvider;

  /// The generation service's `/generate` address.
  final Uri _endpoint;

  /// Generates flashcards for [materialIds] and the given settings.
  ///
  /// Throws [WorkerUnreachableException] or [WorkerResponseException] on
  /// failure, never a raw exception. [isRetake] tells the generation
  /// service this is a retake of a previous attempt with the same
  /// settings.
  Future<FlashcardGenerationResult> generateFlashcards({
    required List<String> materialIds,
    required List<DifficultyLevel> difficulties,
    required int count,
    String? customPrompt,
    bool isRetake = false,
    List<String> previousTopics = const [],
  }) async {
    // Look up the selected materials' full data.
    final allMaterials = await fetchMaterials();
    final materials = allMaterials
        .where((m) => materialIds.contains(m.materialId))
        .toList();

    // Stop here, before generating anything, if this is a retake and a
    // material was deleted.
    if (isRetake &&
        sessionHasDeletedMaterial(
          materialIds,
          allMaterials.map((m) => m.materialId).toSet(),
        )) {
      throw SessionMaterialDeletedException();
    }

    // Get the student's ID token for the request.
    String? token;
    try {
      token = await _idTokenProvider();
    } catch (_) {
      token = null;
    }
    if (token == null) {
      // No signed-in student to get a token from. Fails locally instead
      // of sending a request that could never succeed.
      throw WorkerUnreachableException();
    }

    // Send the request to the generation service.
    http.Response response;
    try {
      response = await _httpClient
          .post(
            _endpoint,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              // Request shape and settings.
              'type': 'flashcard',
              'count': count,
              'difficulty': difficulties.map((d) => d.toJson()).toList(),
              if (customPrompt != null && customPrompt.trim().isNotEmpty)
                'customPrompt': customPrompt.trim(),
              // The selected materials' titles and extracted text.
              'materials': [
                for (final m in materials)
                  {'title': m.title, 'sourceText': m.extractedText},
              ],
              // Whether this is a retake, plus the previous topics when it is.
              'isRetake': isRetake,
              if (isRetake && previousTopics.isNotEmpty)
                'previousTopics': previousTopics,
            }),
          )
          .timeout(const Duration(seconds: 120));
    } catch (_) {
      throw WorkerUnreachableException();
    }

    // Decode the response body, if it parses as JSON.
    Map<String, dynamic>? body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      body = null;
    }

    // Stop if the response isn't a usable success.
    if (response.statusCode != 200 || body == null || body['items'] is! List) {
      throw WorkerResponseException(response.statusCode, body);
    }

    // Turn each raw item into a FlashcardGenerationItem.
    final items = (body['items'] as List)
        .map(
          (raw) => FlashcardGenerationItem.fromJson(raw as Map<String, dynamic>),
        )
        .toList();

    return FlashcardGenerationResult(
      items: items,
      requestedCount: count,
      note: body['note'] as String?,
      coveredTopics: parseCoveredTopics(body['coveredTopics']),
    );
  }
}
