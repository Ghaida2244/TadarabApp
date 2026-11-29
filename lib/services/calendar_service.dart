import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/calendar_event.dart';
import '../utils/event_time.dart';
import 'reminder_scheduler.dart';

/// A calendar error safe to show directly to the student.
class CalendarFailure implements Exception {
  CalendarFailure(this.message);

  /// The error message shown to the student.
  final String message;

  @override
  String toString() => message;
}

/// Shown when loading calendar events fails.
const _loadFailureMessage =
    "Couldn't load your calendar. Check your connection and try again.";
/// Shown when saving an event fails.
const _saveFailureMessage =
    "Couldn't save your event. Check your connection and try again.";
/// Shown when deleting an event fails.
const _deleteFailureMessage =
    "Couldn't delete this event. Check your connection and try again.";
/// Shown when deleting a course's events fails.
const _deleteCourseEventsFailureMessage =
    "Couldn't delete this course's events. Check your connection and try again.";
/// Shown when loading recent event colors fails.
const _loadRecentColorsFailureMessage =
    "Couldn't load your recent colors. Check your connection and try again.";
/// Shown when loading saved event colors fails.
const _loadSavedColorsFailureMessage =
    "Couldn't load your saved colors. Check your connection and try again.";

/// The most operations Firestore allows in one batched write.
const _maxBatchSize = 500;

/// The field on `users/{uid}` that stores Add Event's saved quick-colors.
const _savedEventColorsField = 'savedEventColors';

/// The most quick-colors ever saved for one student.
const _kMaxSavedEventColors = 5;

/// The most event documents ever read in one search for recent colors.
/// Filtering out events linked to a course happens after the fetch, not in
/// the query, to avoid needing a new composite index. A student with more
/// than this many events may miss a few of the student's most recent colors.
const _kStandaloneColorFetchCap = 200;

/// Reads and writes a student's calendar events and saved event colors in
/// Firestore, and cancels reminders when an event is deleted or a course's
/// events are removed.
class CalendarService {
  /// Creates the service. Each parameter can be replaced with a test
  /// double; the real Firebase service is used when one is not given.
  CalendarService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    ReminderScheduler? reminderScheduler,
  }) : _firestoreOverride = firestore,
       _authOverride = auth,
       _reminderSchedulerOverride = reminderScheduler;

  /// A test-supplied Firestore instance; null means use the real one.
  final FirebaseFirestore? _firestoreOverride;

  /// A test-supplied Auth instance; null means use the real one.
  final FirebaseAuth? _authOverride;

  /// A test-supplied reminder scheduler; null means use the real one.
  final ReminderScheduler? _reminderSchedulerOverride;

  /// The reminder scheduler used to cancel reminders.
  late final ReminderScheduler _reminders =
      _reminderSchedulerOverride ?? ReminderScheduler();

  // Returns the test override when given, otherwise the real service.
  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;
  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;

  /// The signed-in student's user ID, or null if nobody is signed in.
  String? get currentUid => _auth.currentUser?.uid;

  /// The signed-in student's email, stamped onto every event written.
  String? get currentEmail => _auth.currentUser?.email;

  /// The Firestore reference to a student's events collection.
  CollectionReference<Map<String, dynamic>> _events(String uid) =>
      _firestore.collection('users').doc(uid).collection('events');

  /// The Firestore reference to a student's own user document.
  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _firestore.collection('users').doc(uid);

  /// Streams every event whose date falls inside [month], soonest first.
  /// Used by the Calendar screen's month grid.
  Stream<List<CalendarEvent>> watchEventsForMonth(String uid, DateTime month) {
    // Work out the month's start and end dates.
    final start = firstOfMonth(month);
    final end = addMonths(start, 1);
    // Query every event with a date inside that range, ordered by date.
    return _events(uid)
        .where('eventDate', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('eventDate', isLessThan: Timestamp.fromDate(end))
        .orderBy('eventDate')
        .snapshots()
        // Turn each document into a CalendarEvent.
        .map((snap) => snap.docs.map(CalendarEvent.fromFirestore).toList())
        // Turn any stream error into a CalendarFailure.
        .handleError((Object _) => throw CalendarFailure(_loadFailureMessage));
  }

  /// Streams every event whose date falls inside [year], soonest first.
  /// Used by the Calendar screen's year view.
  Stream<List<CalendarEvent>> watchEventsForYear(String uid, int year) {
    // Work out the year's start and end dates.
    final start = DateTime(year, 1, 1);
    final end = DateTime(year + 1, 1, 1);
    // Query every event with a date inside that range, ordered by date.
    return _events(uid)
        .where('eventDate', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('eventDate', isLessThan: Timestamp.fromDate(end))
        .orderBy('eventDate')
        .snapshots()
        // Turn each document into a CalendarEvent.
        .map((snap) => snap.docs.map(CalendarEvent.fromFirestore).toList())
        // Turn any stream error into a CalendarFailure.
        .handleError((Object _) => throw CalendarFailure(_loadFailureMessage));
  }

  /// Reserves a new event document ID without writing anything. Used so
  /// the Add Event screen can schedule a reminder before the event itself
  /// is saved.
  String newEventId(String uid) => _events(uid).doc().id;

  /// Saves a new event and returns its document ID. Used when the student
  /// submits the Add Event form.
  Future<String> addEvent(String uid, CalendarEvent event) async {
    try {
      // Convert the event to Firestore data.
      final data = event.toFirestore();
      // Fill in the email when the event doesn't already carry one.
      if (event.email.isEmpty) data['email'] = currentEmail ?? '';
      // Save under the reserved ID when one was given.
      if (event.eventId.isNotEmpty) {
        await _events(uid).doc(event.eventId).set(data);
        return event.eventId;
      }
      // Otherwise let Firestore assign a new ID.
      final ref = await _events(uid).add(data);
      return ref.id;
    } catch (_) {
      throw CalendarFailure(_saveFailureMessage);
    }
  }

  /// Deletes one event and cancels its reminder. Used by the day-details
  /// sheet's delete action.
  Future<void> deleteEvent(String uid, String eventId) async {
    try {
      // Delete the event document.
      await _events(uid).doc(eventId).delete();
    } catch (_) {
      throw CalendarFailure(_deleteFailureMessage);
    }
    // Cancel the reminder only after the delete succeeds.
    await _reminders.cancelReminder(eventId);
  }

  /// Deletes every event linked to [courseId] and cancels their reminders,
  /// returning how many were deleted. Called by the Courses feature when a
  /// course is deleted.
  Future<int> deleteEventsForCourse(String uid, String courseId) async {
    final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;
    try {
      // Find every event linked to this course.
      final snap = await _events(
        uid,
      ).where('courseId', isEqualTo: courseId).get();
      docs = snap.docs;
    } catch (_) {
      throw CalendarFailure(_deleteCourseEventsFailureMessage);
    }

    // Delete the events in batches of at most 500, Firestore's limit.
    for (var start = 0; start < docs.length; start += _maxBatchSize) {
      final chunk = docs.skip(start).take(_maxBatchSize).toList();
      try {
        final batch = _firestore.batch();
        for (final doc in chunk) {
          batch.delete(doc.reference);
        }
        await batch.commit();
      } catch (_) {
        throw CalendarFailure(_deleteCourseEventsFailureMessage);
      }
      // Cancel this batch's reminders once its delete has committed.
      for (final doc in chunk) {
        await _reminders.cancelReminder(doc.id);
      }
    }
    return docs.length;
  }

  /// Returns the student's recent colors from events that aren't linked to
  /// a course, most recently used first, up to [limit]. Used to seed Add
  /// Event's saved colors and by Add course to see which colors are taken.
  ///
  /// Events are ordered by their own date because an event has no creation
  /// time. Reads at most [fetchCap] documents; pass null to read them all.
  Future<List<String>> standaloneEventColorsMostRecentFirst(
    String uid, {
    int limit = 5,
    int? fetchCap = _kStandaloneColorFetchCap,
  }) async {
    final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;
    try {
      // Fetch events ordered by date, newest first, up to the fetch cap.
      var query = _events(uid).orderBy('eventDate', descending: true);
      if (fetchCap != null) query = query.limit(fetchCap);
      final snap = await query.get();
      docs = snap.docs;
    } catch (_) {
      throw CalendarFailure(_loadRecentColorsFailureMessage);
    }

    // Collects each distinct standalone color found so far.
    final colors = <String>[];
    // Tracks colors already collected, so none is added twice.
    final seen = <String>{};
    for (final doc in docs) {
      final event = CalendarEvent.fromFirestore(doc);
      // Skip events that are linked to a course.
      if (event.courseId != null) continue;
      // Collect this color if it hasn't been seen yet.
      if (seen.add(event.color.toUpperCase())) colors.add(event.color);
      // Stop once enough colors have been collected.
      if (colors.length >= limit) break;
    }
    return colors;
  }

  /// Pulls the saved event-colors list out of a user document's data, or
  /// returns an empty list if it isn't there.
  List<String> _savedColorsFrom(Map<String, dynamic>? data) {
    final raw = data?[_savedEventColorsField];
    if (raw is List) return raw.whereType<String>().toList();
    return [];
  }

  /// Loads the student's saved quick-colors for Add Event's color row,
  /// seeding them from the student's recent standalone events the first
  /// time this is called for the student's account.
  Future<List<String>> loadSavedEventColors(String uid) async {
    Map<String, dynamic>? data;
    try {
      // Read the student's own user document.
      final snap = await _userDoc(uid).get();
      data = snap.data();
    } catch (_) {
      throw CalendarFailure(_loadSavedColorsFailureMessage);
    }

    // Return the saved list if the field already exists.
    if (data != null && data.containsKey(_savedEventColorsField)) {
      return _savedColorsFrom(data);
    }

    // Build a starting list from the student's recent standalone-event colors.
    final seeded = await standaloneEventColorsMostRecentFirst(
      uid,
      limit: _kMaxSavedEventColors,
    );
    try {
      // Save the starting list for next time.
      await _userDoc(
        uid,
      ).set({_savedEventColorsField: seeded}, SetOptions(merge: true));
    } catch (_) {
      // Ignore any failure; the next load simply seeds again.
    }
    return seeded;
  }

  /// Moves [colorHex] to the front of the student's saved event-color list,
  /// or adds it there if there's room. Used when an event is saved with a
  /// standalone color.
  Future<void> recordStandaloneEventColor(String uid, String colorHex) async {
    try {
      await _firestore.runTransaction((txn) async {
        // Read the current saved list inside the transaction.
        final snap = await txn.get(_userDoc(uid));
        final current = _savedColorsFrom(snap.data());
        final upper = colorHex.toUpperCase();
        // Remove the color from its old spot, if it was already there.
        final withoutIt = current
            .where((c) => c.toUpperCase() != upper)
            .toList();
        final wasPresent = withoutIt.length != current.length;
        // Stop without saving if the list is full and the color is new.
        if (!wasPresent && current.length >= _kMaxSavedEventColors) {
          return;
        }
        // Save the color at the front of the list.
        txn.set(_userDoc(uid), {
          _savedEventColorsField: [colorHex, ...withoutIt],
        }, SetOptions(merge: true));
      });
    } catch (_) {
      // Ignore any failure; the event save that triggered this still succeeds.
    }
  }

  /// Removes [colorHex] from the student's saved event-color list. Used
  /// when the student removes a color from Add Event's color row.
  Future<void> removeSavedEventColor(String uid, String colorHex) async {
    final upper = colorHex.toUpperCase();
    try {
      await _firestore.runTransaction((txn) async {
        // Read the current saved list inside the transaction.
        final snap = await txn.get(_userDoc(uid));
        final current = _savedColorsFrom(snap.data());
        final updated = current.where((c) => c.toUpperCase() != upper).toList();
        // Stop without saving if the color wasn't in the list.
        if (updated.length == current.length) return;
        // Save the list without that color.
        txn.set(_userDoc(uid), {
          _savedEventColorsField: updated,
        }, SetOptions(merge: true));
      });
    } catch (_) {
      // Ignore any failure; the screen updates its own row regardless.
    }
  }
}

/// Groups [events] by their local calendar day, for the month grid's dots
/// and the day-details sheet.
Map<DateTime, List<CalendarEvent>> groupEventsByDay(
  List<CalendarEvent> events,
) {
  // Collects each day's events as they are grouped.
  final grouped = <DateTime, List<CalendarEvent>>{};
  for (final event in events) {
    grouped.putIfAbsent(dateOnlyOf(event), () => []).add(event);
  }
  // Sort each day's events by time.
  for (final list in grouped.values) {
    list.sort((a, b) => eventDateTime(a).compareTo(eventDateTime(b)));
  }
  return grouped;
}

/// Returns the local calendar day an event belongs to, with time-of-day
/// stripped.
DateTime dateOnlyOf(CalendarEvent event) => DateTime(
  event.eventDate.year,
  event.eventDate.month,
  event.eventDate.day,
);
