import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../models/enums.dart';
import 'generation_topics.dart';

/// Holds one study material's title and tagged text, ready to send to the
/// generation service.
class GenerationMaterial {
  GenerationMaterial({required this.title, required this.sourceText});

  /// The material's title.
  final String title;

  /// The material's extracted, tagged text.
  final String sourceText;

  /// Returns the material as a map, ready to send as JSON.
  Map<String, dynamic> toJson() => {'title': title, 'sourceText': sourceText};
}

/// Holds one quiz question returned by the generation service.
class GeneratedQuizItem {
  GeneratedQuizItem({
    required this.questionText,
    required this.options,
    required this.correctAnswer,
    required this.explanation,
    required this.sourceLocation,
    required this.difficulty,
  });

  /// The question's text.
  final String questionText;

  /// The question's answer choices.
  final List<String> options;

  /// The correct answer.
  final String correctAnswer;

  /// Explains why the correct answer is correct.
  final String explanation;

  /// Where in the material this question came from.
  final String sourceLocation;

  /// The question's difficulty level.
  final DifficultyLevel difficulty;

  /// Builds one quiz question from the generation service's JSON reply.
  factory GeneratedQuizItem.fromJson(Map<String, dynamic> json) {
    return GeneratedQuizItem(
      questionText: json['questionText'] as String,
      options: List<String>.from(json['options'] as List),
      correctAnswer: json['correctAnswer'] as String,
      explanation: json['explanation'] as String,
      sourceLocation: json['sourceLocation'] as String,
      difficulty: DifficultyLevelJson.fromJson(json['difficulty'] as String),
    );
  }
}

/// Holds the questions generated for one request, plus an optional note
/// from the generation service.
class GenerationResult {
  GenerationResult({required this.items, this.note, this.coveredTopics = const []});

  /// The questions actually generated.
  final List<GeneratedQuizItem> items;

  /// An optional message from the generation service, shown to the student
  /// directly.
  final String? note;

  /// Topics the generation service reports this batch actually covered.
  final List<String> coveredTopics;
}

/// Signals that a generation request failed (network, not signed in,
/// generation service error, or timeout).
/// Its message is for debugging only and is never shown to the student.
class GenerationFailure implements Exception {
  GenerationFailure(this.message, {this.isUnreachable = false});

  /// Debug detail about the failure; never shown to the student.
  final String message;

  /// True only when the generation service could not be reached at all
  /// (network or timeout).
  final bool isUnreachable;

  @override
  String toString() => message;
}

/// Sends a quiz-generation request to the generation service and returns
/// the generated questions.
class QuizGenerationService {
  /// Creates the service. The HTTP client, the token source, and the web
  /// address can be replaced during testing; otherwise the real ones are used.
  QuizGenerationService({
    http.Client? httpClient,
    Future<String?> Function()? idTokenProvider,
    Uri? endpoint,
  }) : _httpClient = httpClient ?? http.Client(),
       _idTokenProvider = idTokenProvider ?? _defaultIdTokenProvider,
       _endpoint =
           endpoint ??
           Uri.parse('https://tadarab-ai-worker.tadarab.workers.dev/generate');

  /// Sends the HTTP request to the generation service.
  final http.Client _httpClient;

  /// Gets the signed-in student's Firebase ID token.
  final Future<String?> Function() _idTokenProvider;

  /// The generation service's web address.
  final Uri _endpoint;

  /// Returns the real signed-in student's Firebase ID token, or null when
  /// nobody is signed in.
  static Future<String?> _defaultIdTokenProvider() {
    return FirebaseAuth.instance.currentUser?.getIdToken() ??
        Future.value(null);
  }

  /// Requests quiz questions from the generation service for the selected
  /// materials and settings. On a retake, it also sends the topics already
  /// practised to avoid repeating them. Throws a GenerationFailure when the
  /// request fails.
  Future<GenerationResult> generateQuiz({
    required int count,
    required List<DifficultyLevel> difficulties,
    String? customPrompt,
    required List<GenerationMaterial> materials,
    bool isRetake = false,
    List<String> previousTopics = const [],
  }) async {
    // Get the student's sign-in token, and stop if they are not signed in.
    final String token;
    try {
      final idToken = await _idTokenProvider();
      if (idToken == null) {
        throw GenerationFailure('Not signed in.');
      }
      token = idToken;
    } on GenerationFailure {
      // Pass on the "not signed in" failure unchanged.
      rethrow;
    } catch (_) {
      // Stop if the token cannot be read.
      throw GenerationFailure('Could not verify sign-in.');
    }

    // Send the generation request to the generation service.
    http.Response response;
    try {
      response = await _httpClient
          .post(
            _endpoint,
            headers: {
              // Request headers, including the student's token to verify their identity.
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              // Session settings chosen by the student.
              'type': 'quiz',
              'count': count,
              'difficulty': difficulties.map((d) => d.toJson()).toList(),
              if (customPrompt != null && customPrompt.trim().isNotEmpty)
                'customPrompt': customPrompt.trim(),
              // Study materials and their extracted text.
              'materials': materials.map((m) => m.toJson()).toList(),
              // Whether this request is a retake.
              'isRetake': isRetake,
              // Topics already practised, sent only on a retake.
              if (isRetake && previousTopics.isNotEmpty)
                'previousTopics': previousTopics,
            }),
          )
          // Stop waiting if the service does not reply within 120 seconds.
          .timeout(const Duration(seconds: 120));
    } catch (_) {
      // Stop if the generation service cannot be reached.
      throw GenerationFailure(
        'Could not reach the Worker.',
        isUnreachable: true,
      );
    }

    // Try to read the reply as JSON.
    Map<String, dynamic>? body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      body = null;
    }

    // Stop if the generation service returns an error.
    if (response.statusCode != 200) {
      throw GenerationFailure(
        'Worker returned ${response.statusCode}.',
      );
    }
    // Stop if the reply has no usable items.
    if (body == null || body['items'] is! List) {
      throw GenerationFailure('Worker returned an unexpected response.');
    }

    // Turn each returned item into a quiz question.
    final items = (body['items'] as List)
        .map((raw) => GeneratedQuizItem.fromJson(raw as Map<String, dynamic>))
        .toList();

    // Return the questions, the service's note, and the covered topics.
    return GenerationResult(
      items: items,
      note: body['note'] as String?,
      coveredTopics: parseCoveredTopics(body['coveredTopics']),
    );
  }
}
