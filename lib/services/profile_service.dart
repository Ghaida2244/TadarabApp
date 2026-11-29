import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../utils/event_time.dart';

/// A profile error safe to show directly to the student.
class ProfileFailure implements Exception {
  ProfileFailure(this.message);

  /// The error message shown to the student.
  final String message;

  @override
  String toString() => message;
}

/// Shown when saving a profile change fails.
const _saveFailureMessage =
    "Couldn't save your changes. Check your connection and try again.";

/// Writes the student's own name and study reminder settings to Firestore.
/// Writes only the specific fields that changed, since the shared Student
/// model's `copyWith` only accepts the streak fields.
/// Reading the student's profile is not this service's job; the Profile
/// screen watches it through `HomeDataService.watchStudent` instead.
class ProfileService {
  /// Creates the service. [firestore] can be replaced during testing; the
  /// real Firebase instance is used when not given.
  ProfileService({FirebaseFirestore? firestore}) : _firestoreOverride = firestore;

  /// A test-supplied Firestore instance; null means use the real one.
  final FirebaseFirestore? _firestoreOverride;

  // Returns the test override when given, otherwise the real service.
  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;

  /// The Firestore reference to a student's own user document.
  DocumentReference<Map<String, dynamic>> _studentDoc(String uid) =>
      _firestore.collection('users').doc(uid);

  /// Saves a new display name. Used by the Edit Profile screen. Does not
  /// touch Firebase Auth's own display name, since nothing in the app
  /// reads that copy.
  Future<void> updateName(String uid, String name) async {
    try {
      // Write the trimmed name to the student's document.
      await _studentDoc(uid).update({'name': name.trim()});
    } catch (_) {
      throw ProfileFailure(_saveFailureMessage);
    }
  }

   /// Saves the daily study reminder's on/off state and time. The time is
  /// stored as "HH:mm" and cleared when the reminder is off. Used by the
  /// Study Reminder screen.
  Future<void> updateStudyReminder(
    String uid, {
    required bool enabled,
    required TimeOfDay? time,
  }) async {
    try {
      // Write whether the reminder is on, and its time only when it is.
      await _studentDoc(uid).update({
        'reminderEnabled': enabled,
        'reminderTime': enabled && time != null
            ? formatEventTimeForStorage(time)
            : null,
      });
    } catch (_) {
      throw ProfileFailure(_saveFailureMessage);
    }
  }
}
