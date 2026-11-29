import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../models/course.dart';
import '../models/study_material.dart';
import '../utils/default_colors.dart';
import '../utils/error_messages.dart';
import 'calendar_service.dart';
import 'text_extraction_service.dart';

export '../utils/default_colors.dart' show kDefaultCourseColor;

/// A safe-to-show error from a courses or materials operation. Mirrors
/// [AuthFailure]'s role for the auth screens.
class CoursesFailure implements Exception {
  CoursesFailure(this.message);

  /// The error message shown to the student.
  final String message;

  @override
  String toString() => message;
}

/// Limit on a plain Firestore call. Stops a lost connection from leaving
/// the screen stuck with no retry.
const _networkTimeout = Duration(seconds: 15);

/// Limit on the file upload. Longer than a plain Firestore call because
/// the upload can be several MB.
const _uploadTimeout = Duration(seconds: 60);

/// Largest number of deletes committed in one batch, Firestore's limit.
const _maxBatchSize = 500;

/// The five preset course colors offered when creating a course.
const kCoursePresetColors = <String>[
  kDefaultCourseColor, // green
  '#2563EB', // blue
  '#F5A524', // amber
  '#E31B23', // red
  '#7C3AED', // purple
];

/// The largest file size allowed for an upload (10 MB).
const kMaxMaterialFileSizeBytes = 10 * 1024 * 1024;

/// Returns the first two letters of a course name, uppercased, for the
/// course icon. Uses whatever is there if the name is shorter than two
/// characters.
String courseInitials(String courseName) {
  final trimmed = courseName.trim();
  // Return nothing when there is no name at all.
  if (trimmed.isEmpty) return '';
  // Use the whole name when it is shorter than two letters.
  final length = trimmed.length < 2 ? trimmed.length : 2;
  return trimmed.substring(0, length).toUpperCase();
}

/// Checks if a course name is already used by one of the student's own
/// courses. The comparison is case-sensitive, so "IS230" and "is230" can
/// both exist.
bool isCourseNameTaken(String name, List<Course> existingCourses) {
  return existingCourses.any((c) => c.courseName == name);
}

/// Checks if a color is already used by another of the student's courses.
/// [excludingCourseId] lets an edit flow skip the course being edited.
/// The comparison is case-insensitive.
bool isColorTaken(
  String colorHex,
  List<Course> existingCourses, {
  String? excludingCourseId,
}) {
  // Make the comparison case-insensitive.
  final normalized = colorHex.toUpperCase();
  return existingCourses.any(
    (c) =>
        c.courseId != excludingCourseId && c.color.toUpperCase() == normalized,
  );
}

/// Checks if a material title is already used inside this course. The
/// same title is allowed in a different course.
bool isMaterialNameTaken(String title, List<StudyMaterial> existingInCourse) {
  return existingInCourse.any((m) => m.title == title);
}

/// Pairs a course with how many materials it has, for the courses list row.
class CourseListItem {
  /// Creates the pairing of a course and its material count.
  CourseListItem({required this.course, required this.materialCount});

  /// The course this row represents.
  final Course course;

  /// How many materials this course has.
  final int materialCount;
}

/// Firestore- and Storage-backed service for the Courses and Material
/// Upload feature. Can be created with test doubles instead of the real
/// Firebase services.
class CoursesService {
  /// Creates the service. Each parameter can be replaced with a test
  /// double; the real Firebase service is used when one is not given.
  CoursesService({
    FirebaseFirestore? firestore,
    FirebaseStorage? storage,
    FirebaseAuth? auth,
    CalendarService? calendarService,
  }) : _firestoreOverride = firestore,
       _storageOverride = storage,
       _authOverride = auth,
       _calendarServiceOverride = calendarService;

  /// A test-supplied Firestore instance; null means use the real one.
  final FirebaseFirestore? _firestoreOverride;

  /// A test-supplied Storage instance; null means use the real one.
  final FirebaseStorage? _storageOverride;

  /// A test-supplied Auth instance; null means use the real one.
  final FirebaseAuth? _authOverride;

  /// A test-supplied Calendar service; null means use the real one.
  final CalendarService? _calendarServiceOverride;

  // Returns the test override when given, otherwise the real service.
  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;
  FirebaseStorage get _storage => _storageOverride ?? FirebaseStorage.instance;
  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;

  /// The calendar service used to delete a course's events. Reuses
  /// [CalendarService.deleteEventsForCourse] instead of repeating event
  /// deletion here.
  late final CalendarService _calendarService =
      _calendarServiceOverride ?? CalendarService();

  /// The signed-in student's user ID, or null if nobody is signed in.
  String? get currentUid => _auth.currentUser?.uid;

  /// The Firestore reference to a student's courses collection.
  CollectionReference<Map<String, dynamic>> _coursesRef(String uid) =>
      _firestore.collection('users').doc(uid).collection('courses');

  /// The Firestore reference to one course's materials collection.
  CollectionReference<Map<String, dynamic>> _materialsRef(
    String uid,
    String courseId,
  ) => _coursesRef(uid).doc(courseId).collection('materials');

  /// The Firestore reference to a student's quiz sessions collection.
  CollectionReference<Map<String, dynamic>> _quizSessionsRef(String uid) =>
      _firestore.collection('users').doc(uid).collection('quizSessions');

  /// The Firestore reference to a student's flashcard sessions collection.
  CollectionReference<Map<String, dynamic>> _flashcardSessionsRef(
    String uid,
  ) => _firestore.collection('users').doc(uid).collection('flashcardSessions');

  /// Returns every course belonging to a student.
  Future<List<Course>> fetchCourses(String uid) async {
    try {
      // Read every course document for this student.
      final snap = await _coursesRef(uid).get().timeout(_networkTimeout);
      // Turn each document into a Course.
      return snap.docs.map(Course.fromFirestore).toList();
    } on FirebaseException {
      // A Firestore error is treated as a network failure.
      throw CoursesFailure(kNetworkFailureMessage);
    } on TimeoutException {
      // Taking too long is treated as a network failure too.
      throw CoursesFailure(kNetworkFailureMessage);
    }
  }

  /// Returns every course with its material count, for the courses list.
  /// Runs one count query per course in parallel instead of reading every
  /// material document.
  Future<List<CourseListItem>> fetchCoursesWithMaterialCounts(
    String uid,
  ) async {
    // Get the student's courses first.
    final courses = await fetchCourses(uid);
    // Count each course's materials at the same time.
    final counts = await Future.wait(
      courses.map((c) => _materialCount(uid, c.courseId)),
    );
    // Pair each course with its own count.
    return [
      for (var i = 0; i < courses.length; i++)
        CourseListItem(course: courses[i], materialCount: counts[i]),
    ];
  }

  /// Counts how many materials a course has, without reading the documents.
  Future<int> _materialCount(String uid, String courseId) async {
    try {
      // Ask Firestore for the count only, not the documents.
      final snapshot = await _materialsRef(
        uid,
        courseId,
      ).count().get().timeout(_networkTimeout);
      // Treat a missing count as zero.
      return snapshot.count ?? 0;
    } on FirebaseException {
      // A Firestore error is treated as a network failure.
      throw CoursesFailure(kNetworkFailureMessage);
    } on TimeoutException {
      // Taking too long is treated as a network failure too.
      throw CoursesFailure(kNetworkFailureMessage);
    }
  }

  /// Returns every study material in a course.
  Future<List<StudyMaterial>> fetchMaterials(
    String uid,
    String courseId,
  ) async {
    try {
      // Read every material document in this course.
      final snap = await _materialsRef(
        uid,
        courseId,
      ).get().timeout(_networkTimeout);
      // Turn each document into a StudyMaterial.
      return snap.docs.map(StudyMaterial.fromFirestore).toList();
    } on FirebaseException {
      // A Firestore error is treated as a network failure.
      throw CoursesFailure(kNetworkFailureMessage);
    } on TimeoutException {
      // Taking too long is treated as a network failure too.
      throw CoursesFailure(kNetworkFailureMessage);
    }
  }

  /// Creates a course document. The caller checks the name and color are
  /// not already used before calling this.
  Future<Course> createCourse(
    String uid, {
    required String courseName,
    required String color,
  }) async {
    try {
      // Reserve a new document ID for the course.
      final docRef = _coursesRef(uid).doc();
      // Build the course, using the signed-in student's email.
      final course = Course(
        courseId: docRef.id,
        courseName: courseName,
        color: color,
        email: _auth.currentUser?.email ?? '',
      );
      // Save the course document.
      await docRef.set(course.toFirestore()).timeout(_networkTimeout);
      return course;
    } on FirebaseException {
      // A Firestore error is treated as a network failure.
      throw CoursesFailure(kNetworkFailureMessage);
    } on TimeoutException {
      // Taking too long is treated as a network failure too.
      throw CoursesFailure(kNetworkFailureMessage);
    }
  }

  /// Deletes a course and everything that belongs to it: its calendar
  /// events (with their reminders), its quiz and flashcard sessions (with
  /// their questions or flashcards), its materials, then the course
  /// document itself.
  ///
  /// Deletes the events first, through
  /// [CalendarService.deleteEventsForCourse], then the sessions, through
  /// [_deleteSessionsForCourse]. If either step fails, the course and its
  /// materials are left in place and the student can retry. A failed
  /// session delete can leave some sessions already deleted; the retry
  /// removes the rest.
  Future<void> deleteCourse(String uid, String courseId) async {
    try {
      // Read the course's materials before deleting anything.
      final materialsSnap = await _materialsRef(
        uid,
        courseId,
      ).get().timeout(_networkTimeout);

      try {
        // Delete the course's calendar events and their reminders first.
        await _calendarService.deleteEventsForCourse(uid, courseId);
      } on CalendarFailure {
        // Stop here if the events could not be deleted.
        throw CoursesFailure(kNetworkFailureMessage);
      }

      // Delete the course's quiz and flashcard sessions next.
      await _deleteSessionsForCourse(uid, courseId);

      // Delete every material document and the course document together.
      final batch = _firestore.batch();
      for (final doc in materialsSnap.docs) {
        batch.delete(doc.reference);
      }
      batch.delete(_coursesRef(uid).doc(courseId));
      await batch.commit().timeout(_networkTimeout);

      // Delete each material's file. A failure here is ignored, since the
      // Firestore data is already deleted.
      for (final doc in materialsSnap.docs) {
        final material = StudyMaterial.fromFirestore(doc);
        try {
          await _storage
              .ref(material.document)
              .delete()
              .timeout(_networkTimeout);
        } catch (_) {
          // The file is left behind; nothing in Firestore points to it any more.
        }
      }
    } on FirebaseException {
      // A Firestore error is treated as a network failure.
      throw CoursesFailure(kNetworkFailureMessage);
    } on TimeoutException {
      // Taking too long is treated as a network failure too.
      throw CoursesFailure(kNetworkFailureMessage);
    }
  }

  /// Deletes every quiz and flashcard session that belongs to
  /// [courseId], including each session's `questions` or `flashcards`
  /// subcollection documents. Commits the deletes in batches of at most
  /// [_maxBatchSize], Firestore's limit per batch. Any Firestore or
  /// timeout error propagates to [deleteCourse]'s own catch clauses.
  Future<void> _deleteSessionsForCourse(String uid, String courseId) async {
    // Find every quiz and flashcard session linked to this course.
    final quizSnap = await _quizSessionsRef(uid)
        .where('courseId', isEqualTo: courseId)
        .get()
        .timeout(_networkTimeout);
    final flashcardSnap = await _flashcardSessionsRef(uid)
        .where('courseId', isEqualTo: courseId)
        .get()
        .timeout(_networkTimeout);

    // Collect every document to delete: each session, plus its own
    // questions or flashcards.
    final refs = <DocumentReference<Map<String, dynamic>>>[];
    for (final doc in quizSnap.docs) {
      final questions = await doc.reference
          .collection('questions')
          .get()
          .timeout(_networkTimeout);
      refs.addAll(questions.docs.map((q) => q.reference));
      refs.add(doc.reference);
    }
    for (final doc in flashcardSnap.docs) {
      final flashcards = await doc.reference
          .collection('flashcards')
          .get()
          .timeout(_networkTimeout);
      refs.addAll(flashcards.docs.map((f) => f.reference));
      refs.add(doc.reference);
    }

    // Delete the collected documents in batches of at most _maxBatchSize.
    for (var start = 0; start < refs.length; start += _maxBatchSize) {
      final chunk = refs.skip(start).take(_maxBatchSize);
      final batch = _firestore.batch();
      for (final ref in chunk) {
        batch.delete(ref);
      }
      await batch.commit().timeout(_networkTimeout);
    }
  }

  /// Uploads a file to Storage, extracts its text, then saves the new
  /// material. Deletes the uploaded file and stops if extraction fails or
  /// finds no text.
  Future<StudyMaterial> uploadMaterial({
    required String uid,
    required String courseId,
    required String title,
    required String type,
    required Uint8List bytes,
    void Function(double progress)? onProgress,
  }) async {
    // Reserve a new document ID and build the file's Storage path.
    final docRef = _materialsRef(uid, courseId).doc();
    final storagePath =
        'users/$uid/courses/$courseId/materials/${docRef.id}.$type';
    final ref = _storage.ref(storagePath);

    try {
      // Start uploading the raw file.
      final task = ref.putData(bytes);
      if (onProgress != null) {
        // Report upload progress as it comes in.
        task.snapshotEvents.listen((snapshot) {
          if (snapshot.totalBytes > 0) {
            onProgress(snapshot.bytesTransferred / snapshot.totalBytes);
          }
        });
      }
      await task.timeout(
        _uploadTimeout,
        onTimeout: () {
          // Cancel the upload once it has taken too long.
          task.cancel();
          throw TimeoutException('Upload timed out');
        },
      );
    } on FirebaseException {
      // A Firestore error is treated as a network failure.
      throw CoursesFailure(kNetworkFailureMessage);
    } on TimeoutException {
      // Taking too long is treated as a network failure too.
      throw CoursesFailure(kNetworkFailureMessage);
    }

    // Pull the plain text out of the uploaded file.
    String extractedText;
    try {
      extractedText = extractText(bytes: bytes, type: type);
    } on TextExtractionException catch (e) {
      // Delete the uploaded file and stop if extraction fails.
      await _deleteQuietly(ref);
      throw CoursesFailure(e.message);
    } catch (_) {
      // Delete the uploaded file and stop on any other extraction error.
      await _deleteQuietly(ref);
      throw CoursesFailure(kGenericFailureMessage);
    }

    // Stop if no readable text was found in the file.
    if (extractedText.trim().isEmpty) {
      await _deleteQuietly(ref);
      throw CoursesFailure('This file has no readable text.');
    }

    // Build the new material document.
    final material = StudyMaterial(
      materialId: docRef.id,
      title: title,
      type: type,
      document: storagePath,
      courseId: courseId,
      extractedText: extractedText,
      // Used only until the real value is saved below; the screen
      // re-fetches the material from Firestore afterward.
      createdAt: DateTime.now(),
    );
    try {
      // Save the material document.
      await docRef
          .set({
            ...material.toFirestore(),
            // Use the server's own clock, not the device's, for sorting.
            'createdAt': FieldValue.serverTimestamp(),
          })
          .timeout(_networkTimeout);
    } on FirebaseException {
      // Delete the uploaded file and stop on a Firestore error.
      await _deleteQuietly(ref);
      throw CoursesFailure(kNetworkFailureMessage);
    } on TimeoutException {
      // Delete the uploaded file and stop if saving took too long.
      await _deleteQuietly(ref);
      throw CoursesFailure(kNetworkFailureMessage);
    }
    return material;
  }

  /// Deletes one material: its Firestore document, then its file. Leaves
  /// the course, its other materials, and any sessions made from it
  /// untouched.
  Future<void> deleteMaterial(
    String uid,
    String courseId,
    StudyMaterial material,
  ) async {
    try {
      // Delete the material's Firestore document.
      await _materialsRef(
        uid,
        courseId,
      ).doc(material.materialId).delete().timeout(_networkTimeout);
    } on FirebaseException {
      // A Firestore error is treated as a network failure.
      throw CoursesFailure(kNetworkFailureMessage);
    } on TimeoutException {
      // Taking too long is treated as a network failure too.
      throw CoursesFailure(kNetworkFailureMessage);
    }
    // Delete the material's file. A failure here is ignored, since the
    // Firestore document is already deleted.
    await _deleteQuietly(_storage.ref(material.document));
  }

  /// Deletes a Storage file and ignores any error.
  Future<void> _deleteQuietly(Reference ref) async {
    try {
      await ref.delete().timeout(_networkTimeout);
    } catch (_) {
      // Ignore any failure; the file is simply left behind.
    }
  }
}
