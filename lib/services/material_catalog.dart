import 'package:firebase_auth/firebase_auth.dart';

import '../models/study_material.dart';
import 'courses_service.dart';

/// The interface Quiz Setup's material list depends on: fetching a
/// course's materials and the text sent to the generation service for
/// each one. [CoursesMaterialCatalog] is the only implementation.
abstract class MaterialCatalog {
  /// Returns the materials available to pick from for [courseId].
  Future<List<StudyMaterial>> fetchMaterials(String courseId);

  /// Returns the text sent to the generation service for [material].
  Future<String> sourceTextFor(StudyMaterial material);
}

/// The real [MaterialCatalog]: the signed-in student's own courses and
/// materials, read through [CoursesService]. Every material it returns
/// already carries its extracted text, so [sourceTextFor] just reads
/// that field back.
class CoursesMaterialCatalog implements MaterialCatalog {
  /// Creates the catalog. Each parameter can be replaced with a test
  /// double; the real service is used when one is not given.
  CoursesMaterialCatalog({CoursesService? coursesService, FirebaseAuth? auth})
    : _coursesService = coursesService ?? CoursesService(),
      _authOverride = auth;

  /// Reads the student's courses and materials from Firestore.
  final CoursesService _coursesService;

  /// A test-supplied Auth instance; null means use the real one.
  final FirebaseAuth? _authOverride;

  // Returns the test override when given, otherwise the real service.
  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;

  @override
  Future<List<StudyMaterial>> fetchMaterials(String courseId) async {
    // Stop with an empty list if nobody is signed in.
    final uid = _auth.currentUser?.uid;
    if (uid == null) return const [];
    return _coursesService.fetchMaterials(uid, courseId);
  }

  @override
  Future<String> sourceTextFor(StudyMaterial material) async =>
      material.extractedText;
}
