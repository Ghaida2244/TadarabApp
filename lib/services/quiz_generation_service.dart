import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../models/enums.dart';
import 'generation_topics.dart';

/// Holds one study material's title and tagged text, ready to send to the
/// generation Worker.
class GenerationMaterial {
  GenerationMaterial({required this.title, required this.sourceText});

  /// The material's title.
  final String title;

  /// The material's extracted, tagged text.
  final String sourceText;

  /// Returns the material as a map, ready to send as JSON.
  Map<String, dynamic> toJson() => {'title': title, 'sourceText': sourceText};
}

/// Holds one quiz question returned by the generation Worker.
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

  /// Builds one quiz question from the Worker's JSON reply.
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
/// from the Worker.
class GenerationResult {
  GenerationResult({required this.items, this.note, this.coveredTopics = const []});

  /// The questions actually generated.
  final List<GeneratedQuizItem> items;

  /// An optional message from the Worker, shown to the student directly.
  final String? note;

  /// Topics the Worker reports this batch actually covered.
  final List<String> coveredTopics;
}

/// Represents an error that happened while generating a quiz.
class GenerationFailure implements Exception {
  GenerationFailure(this.message);

  /// The error message shown to the student.
  final String message;

  @override
  String toString() => message;
}

/// Sends a quiz-generation request to the generation Worker and returns
/// the generated questions.
class QuizGenerationService {
  QuizGenerationService({
    http.Client? httpClient,
    Future<String?> Function()? idTokenProvider,
    Uri? endpoint,
  }) : _httpClient = httpClient ?? http.Client(),
       _idTokenProvider = idTokenProvider ?? _defaultIdTokenProvider,
       _endpoint =
           endpoint ??
           Uri.parse('https://tadarab-ai-worker.tadarab.workers.dev/generate');

  /// Sends the HTTP request to the generation Worker.
  final http.Client _httpClient;

  /// Gets the signed-in student's Firebase ID token.
  final Future<String?> Function() _idTokenProvider;

  /// The generation Worker's web address.
  final Uri _endpoint;

  /// Returns the real signed-in student's Firebase ID token, or null when
  /// nobody is signed in.
  static Future<String?> _defaultIdTokenProvider() {
    return FirebaseAuth.instance.currentUser?.getIdToken() ??
        Future.value(null);
  }

  /// Requests up to [count] quiz questions for [materials] at the given
  /// [difficulties], with an optional [customPrompt]. Set [isRetake] and
  /// [previousTopics] when generating a fresh set for a retake of an
  /// earlier attempt.
  Future<GenerationResult> generateQuiz({
    required int count,
    required List<DifficultyLevel> difficulties,
    String? customPrompt,
    required List<GenerationMaterial> materials,
    bool isRetake = false,
    List<String> previousTopics = const [],
  }) async {
    final String token;
    // Check that the student is signed in.
    try {
      final idToken = await _idTokenProvider();
      if (idToken == null) {
        throw GenerationFailure('You need to be signed in to generate a quiz.');
      }
      token = idToken;
    } on GenerationFailure {
      rethrow;
    } catch (_) {
      throw GenerationFailure('Could not verify your sign-in — please try again.');
    }

    http.Response response;
    // Send the generation request to the Worker.
    try {
      response = await _httpClient
          .post(
            _endpoint,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'type': 'quiz',
              'count': count,
              'difficulty': difficulties.map((d) => d.toJson()).toList(),
              if (customPrompt != null && customPrompt.trim().isNotEmpty)
                'customPrompt': customPrompt.trim(),
              'materials': materials.map((m) => m.toJson()).toList(),
              'isRetake': isRetake,
              if (isRetake && previousTopics.isNotEmpty)
                'previousTopics': previousTopics,
            }),
          )
          .timeout(const Duration(seconds: 120));
    } catch (_) {
      // Stop if the Worker cannot be reached.
      throw GenerationFailure(
        'Could not reach the quiz generator. Check your connection and try again.',
      );
    }

    // Try to read the Worker's reply as JSON.
    Map<String, dynamic>? body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      body = null;
    }

    // Stop if the Worker reports an error.
    if (response.statusCode != 200) {
      final message = body?['message'] as String?;
      throw GenerationFailure(
        message ?? 'The quiz generator returned an error (${response.statusCode}). Please try again.',
      );
    }
    // Stop if the reply has no usable items.
    if (body == null || body['items'] is! List) {
      throw GenerationFailure('The quiz generator returned an unexpected response. Please try again.');
    }

    // Turn each returned item into a quiz question.
    final items = (body['items'] as List)
        .map((raw) => GeneratedQuizItem.fromJson(raw as Map<String, dynamic>))
        .toList();

    return GenerationResult(
      items: items,
      note: body['note'] as String?,
      coveredTopics: parseCoveredTopics(body['coveredTopics']),
    );
  }
}
