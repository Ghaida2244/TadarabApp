import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/student.dart';

/// Removes the time of day, keeping only the calendar day. This makes day
/// comparisons calendar-based, not a 24-hour window.
DateTime dateOnly(DateTime dateTime) =>
    DateTime(dateTime.year, dateTime.month, dateTime.day);

/// Works out the student's new study streak after a study activity on a
/// given day.
int computeNextStreak({
  required int currentStreak,
  required DateTime? lastStudyDate,
  required DateTime activityDate,
}) {
  // Keep only the calendar day of this activity.
  final today = dateOnly(activityDate);
  // Start a new streak when there is no earlier activity.
  if (lastStudyDate == null) return 1;
  // Keep only the calendar day of the last activity.
  final last = dateOnly(lastStudyDate);
  // Count the calendar days between the two activities.
  final gapInDays = today.difference(last).inDays;
  // Keep the streak for another activity on the same day.
  if (gapInDays <= 0) return currentStreak;
  // Extend the streak for an activity on the next day.
  if (gapInDays == 1) return currentStreak + 1;
  // Restart the streak after missing one day or more.
  return 1;
}

/// Works out the streak to show right now. The stored streak is updated
/// only when a session is completed, and this check hides a streak that
/// has already been broken.
int effectiveStreak({
  required int storedStreak,
  required DateTime? lastStudyDate,
  required DateTime now,
}) {
  // Show no streak at all when there is no recorded study date.
  if (lastStudyDate == null) return 0;
  final gapInDays = dateOnly(now).difference(dateOnly(lastStudyDate)).inDays;
  // Show the stored streak only while it is still within a day of today.
  return gapInDays <= 1 ? storedStreak : 0;
}

/// Saves the result of a committed study session to the student's
/// streak fields in Firestore. Never changes `totalPoints`.
class StreakService {
  /// Creates the service. [firestore] can be replaced during testing;
  /// the real `FirebaseFirestore.instance` is used when it is not given.
  StreakService({FirebaseFirestore? firestore})
    : _firestoreOverride = firestore;

  /// A test-supplied Firestore instance; null means use the real one.
  final FirebaseFirestore? _firestoreOverride;

  // Returns the test override when given, otherwise the real Firestore.
  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;

  /// Records a study activity for the student: works out the new streak
  /// and saves it with the activity's day.
  Future<void> recordStudyActivity({
    required String uid,
    required DateTime activityDate,
  }) async {
    // Read the student's document to get the current streak.
    final docRef = _firestore.collection('users').doc(uid);
    final snapshot = await docRef.get();
    // Stop if the student document does not exist.
    if (!snapshot.exists) return;

    // Work out the new streak from the student's current streak.
    final student = Student.fromFirestore(snapshot);
    final nextStreak = computeNextStreak(
      currentStreak: student.currentStreak,
      lastStudyDate: student.lastStudyDate,
      activityDate: activityDate,
    );

    // Save the new streak count and the activity's calendar day.
    await docRef.update({
      'currentStreak': nextStreak,
      'lastStudyDate': Timestamp.fromDate(dateOnly(activityDate)),
    });
  }
}
