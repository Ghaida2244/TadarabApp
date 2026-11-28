import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/calendar_event.dart';
import '../models/course.dart';
import '../models/flashcard_session.dart';
import '../models/question.dart';
import '../models/quiz_session.dart';
import '../models/student.dart';
import '../utils/event_time.dart' show eventDateTime;
import 'streak_service.dart' show dateOnly;

/// Tells code whether it is dealing with a quiz or a flashcard session.
enum SessionKind { quiz, flashcard }

/// Holds the questions and flashcards studied on one calendar day.
class DailyStudyCount {
  DailyStudyCount({
    required this.date,
    this.questionCount = 0,
    this.flashcardCount = 0,
  });

  /// The calendar day this count is for, with time-of-day discarded.
  final DateTime date;

  /// Questions answered on this day.
  final int questionCount;

  /// Flashcards studied on this day.
  final int flashcardCount;

  /// The two counts added together.
  int get combined => questionCount + flashcardCount;

  /// Returns a copy with [count] more questions added.
  DailyStudyCount addQuestions(int count) => DailyStudyCount(
    date: date,
    questionCount: questionCount + count,
    flashcardCount: flashcardCount,
  );

  /// Returns a copy with [count] more flashcards added.
  DailyStudyCount addFlashcards(int count) => DailyStudyCount(
    date: date,
    questionCount: questionCount,
    flashcardCount: flashcardCount + count,
  );
}

/// Holds the current calendar week's daily study counts, for the Today's
/// Progress card's weekly row.
class WeeklyProgress {
  WeeklyProgress({required this.weekStart, required this.days})
    : assert(days.length == 7);

  /// The Sunday the displayed week starts on, local date-only.
  final DateTime weekStart;

  /// The week's seven days, Sunday to Saturday, index 0 to 6.
  final List<DailyStudyCount> days;

  /// Returns the day's count for [date], or an empty count if the date
  /// falls outside this week.
  DailyStudyCount dayForDate(DateTime date) {
    final offset = dateOnly(date).difference(weekStart).inDays;
    if (offset < 0 || offset > 6) {
      return DailyStudyCount(date: dateOnly(date));
    }
    return days[offset];
  }

  /// Builds a week with all seven days empty. Used as a fallback when an
  /// earlier week fails to load.
  static WeeklyProgress empty(DateTime weekStart) {
    return WeeklyProgress(
      weekStart: weekStart,
      days: List.generate(
        7,
        (i) => DailyStudyCount(date: weekStart.add(Duration(days: i))),
      ),
    );
  }
}

/// Describes an unfinished quiz or flashcard session to resume, with its
/// course name already resolved.
class InProgressSession {
  InProgressSession({
    required this.sessionId,
    required this.kind,
    required this.courseId,
    required this.courseName,
    required this.currentIndex,
    required this.total,
    required this.resumePosition,
  });

  /// The session's document ID.
  final String sessionId;

  /// Whether this is a quiz or a flashcard session.
  final SessionKind kind;

  /// The course this session belongs to.
  final String courseId;

  /// That course's name, already resolved.
  final String courseName;

  /// For a quiz, how many questions have a real answer so far; for
  /// flashcards, the current card index. Can differ from [resumePosition],
  /// since a student can answer out of order.
  final int currentIndex;

  /// How many questions/cards this session has in total.
  final int total;

  /// The 1-based question/card number the Resume button lands on.
  final int resumePosition;
}

/// Pairs a calendar event with its course name, already resolved.
class UpcomingEventView {
  UpcomingEventView({required this.event, this.courseName});

  /// The underlying calendar event.
  final CalendarEvent event;

  /// The event's linked course name, or null if it has none.
  final String? courseName;
}

/// How many days ahead [HomeDataService.fetchUpcomingEvents] looks: today
/// plus this many following days.
const kUpcomingWindowDays = 7;

/// The most raw event documents [HomeDataService.fetchUpcomingEvents] ever
/// fetches for the window, as a safety limit on the read. A student with
/// more events than this inside one window may see an incomplete list
/// until the window moves on.
const kUpcomingSafetyCap = 100;

/// Keeps only the items whose [eventOf] event hasn't started yet, sorted
/// soonest first.
List<T> _notYetStarted<T>(
  List<T> items,
  CalendarEvent Function(T) eventOf, {
  required DateTime now,
}) {
  // Keep only the items whose event is still ahead of now.
  final notStarted = items
      .where((item) => eventDateTime(eventOf(item)).isAfter(now))
      .toList()
    // Sort what's left soonest first.
    ..sort(
      (a, b) =>
          eventDateTime(eventOf(a)).compareTo(eventDateTime(eventOf(b))),
    );
  return notStarted;
}

/// Keeps only the not-yet-started events from [events], sorted soonest
/// first. Used before resolving course names, so a discarded event's name
/// is never looked up.
List<CalendarEvent> notYetStartedUpcoming(
  List<CalendarEvent> events, {
  required DateTime now,
}) => _notYetStarted(events, (e) => e, now: now);

/// Keeps only the not-yet-started views from [views], sorted soonest
/// first. Used to re-filter an already-fetched, already-resolved list.
List<UpcomingEventView> notYetStartedUpcomingViews(
  List<UpcomingEventView> views, {
  required DateTime now,
}) => _notYetStarted(views, (v) => v.event, now: now);

/// Groups one calendar day's not-yet-started events together, soonest
/// first, for the Upcoming section's day cards and stacks.
class UpcomingDayGroup {
  UpcomingDayGroup({required this.day, required this.events});

  /// The calendar day this group is for, with time-of-day stripped.
  final DateTime day;

  /// This day's events, in order by start time.
  final List<UpcomingEventView> events;
}

/// Groups [views] by calendar day. Assumes [views] already arrives
/// not-yet-started and sorted soonest first.
List<UpcomingDayGroup> groupUpcomingByDay(List<UpcomingEventView> views) {
  // Collects each day's events as they are grouped.
  final eventsByDay = <DateTime, List<UpcomingEventView>>{};
  // Tracks the order days first appear in, so groups come out in that order.
  final dayOrder = <DateTime>[];
  for (final view in views) {
    final day = dateOnly(view.event.eventDate);
    final existing = eventsByDay[day];
    if (existing == null) {
      eventsByDay[day] = [view];
      dayOrder.add(day);
    } else {
      existing.add(view);
    }
  }
  // Build the final list of day groups in that same order.
  return [
    for (final day in dayOrder)
      UpcomingDayGroup(day: day, events: eventsByDay[day]!),
  ];
}

/// Returns the Sunday (local date-only) of the week containing [now].
DateTime startOfWeek(DateTime now) {
  final today = dateOnly(now);
  // DateTime.weekday: Monday=1 .. Sunday=7; days since Sunday = weekday % 7.
  return today.subtract(Duration(days: today.weekday % 7));
}

/// Folds a list of per-session activity entries into the 7-day array for
/// [weekStart]'s week. Entries outside the week are ignored.
WeeklyProgress aggregateWeeklyProgress({
  required DateTime weekStart,
  required List<({DateTime date, int questionCount, int flashcardCount})>
  entries,
}) {
  // Start with seven empty days.
  final days = List.generate(
    7,
    (i) => DailyStudyCount(date: weekStart.add(Duration(days: i))),
  );
  for (final entry in entries) {
    final offset = dateOnly(entry.date).difference(weekStart).inDays;
    // Skip an entry whose date falls outside this week.
    if (offset < 0 || offset > 6) continue;
    // Add this entry's counts to its matching day.
    days[offset] = days[offset]
        .addQuestions(entry.questionCount)
        .addFlashcards(entry.flashcardCount);
  }
  return WeeklyProgress(weekStart: weekStart, days: days);
}

/// Reads the data the Home screen needs from Firestore: the student's
/// profile, weekly progress, resumable session, courses, and upcoming
/// events.
class HomeDataService {
  /// Creates the service. [firestore] and [auth] can be replaced during
  /// testing; the real Firebase instances are used when not given.
  HomeDataService({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _firestoreOverride = firestore,
      _authOverride = auth;

  /// A test-supplied Firestore instance; null means use the real one.
  final FirebaseFirestore? _firestoreOverride;

  /// A test-supplied Auth instance; null means use the real one.
  final FirebaseAuth? _authOverride;

  // Returns the test override when given, otherwise the real service.
  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;
  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;

  /// The signed-in student's user ID, or null if nobody is signed in.
  String? get currentUid => _auth.currentUser?.uid;

  /// Streams the student's profile document, or null if it doesn't exist.
  Stream<Student?> watchStudent(String uid) {
    return _firestore.collection('users').doc(uid).snapshots().map((doc) {
      if (!doc.exists) return null;
      return Student.fromFirestore(doc);
    });
  }

  /// Returns the current calendar week's study counts, for the Today's
  /// Progress card.
  Future<WeeklyProgress> fetchWeeklyProgress(
    String uid, {
    DateTime? now,
  }) async {
    // Work out the week's start and end dates.
    final weekStart = startOfWeek(now ?? DateTime.now());
    final weekEnd = weekStart.add(const Duration(days: 7));
    final usersRef = _firestore.collection('users').doc(uid);

    // Fetch completed quiz sessions finished inside this week.
    final quizSnap = await usersRef
        .collection('quizSessions')
        .where('isSessionCompleted', isEqualTo: true)
        .where(
          'completedAt',
          isGreaterThanOrEqualTo: Timestamp.fromDate(weekStart),
        )
        .where('completedAt', isLessThan: Timestamp.fromDate(weekEnd))
        .get();
    // Fetch completed flashcard sessions finished inside this week.
    final flashcardSnap = await usersRef
        .collection('flashcardSessions')
        .where('isSessionCompleted', isEqualTo: true)
        .where(
          'completedAt',
          isGreaterThanOrEqualTo: Timestamp.fromDate(weekStart),
        )
        .where('completedAt', isLessThan: Timestamp.fromDate(weekEnd))
        .get();

    // Turn both results into one combined list of activity entries.
    final entries = <({DateTime date, int questionCount, int flashcardCount})>[
      for (final quiz in quizSnap.docs.map(QuizSession.fromFirestore))
        (
          date: quiz.completedAt!,
          questionCount: quiz.numberOfQuestions,
          flashcardCount: 0,
        ),
      for (final flashcard in flashcardSnap.docs.map(
        FlashcardSession.fromFirestore,
      ))
        (
          date: flashcard.completedAt!,
          questionCount: 0,
          flashcardCount: flashcard.numberOfFlashcards,
        ),
    ];

    // Fold the entries into the week's seven days.
    return aggregateWeeklyProgress(weekStart: weekStart, entries: entries);
  }

  /// Returns the most recently created unfinished session, quiz or
  /// flashcard, if any. Used by the Home screen's Continue/Start card.
  Future<InProgressSession?> fetchInProgressSession(String uid) async {
    final usersRef = _firestore.collection('users').doc(uid);

    // Fetch the newest unfinished quiz session.
    final quizSnap = await usersRef
        .collection('quizSessions')
        .where('isSessionCompleted', isEqualTo: false)
        .orderBy('createdAt', descending: true)
        .limit(1)
        .get();
    // Fetch the newest unfinished flashcard session.
    final flashcardSnap = await usersRef
        .collection('flashcardSessions')
        .where('isSessionCompleted', isEqualTo: false)
        .orderBy('createdAt', descending: true)
        .limit(1)
        .get();

    QuizSession? quiz = quizSnap.docs.isEmpty
        ? null
        : QuizSession.fromFirestore(quizSnap.docs.first);
    FlashcardSession? flashcard = flashcardSnap.docs.isEmpty
        ? null
        : FlashcardSession.fromFirestore(flashcardSnap.docs.first);

    // Stop if neither a quiz nor a flashcard session exists.
    if (quiz == null && flashcard == null) return null;

    // Pick whichever of the two was created more recently.
    final useQuiz =
        flashcard == null ||
        (quiz != null && quiz.createdAt.isAfter(flashcard.createdAt));
    if (useQuiz) {
      final courseName = await _courseName(uid, quiz!.courseId);
      // currentQuestionIndex only advances on Next, so it undercounts a
      // question already answered but not yet moved past. Count real
      // answers instead for the displayed progress.
      final answered = await _countAnsweredQuestions(uid, quiz.sessionId);
      return InProgressSession(
        sessionId: quiz.sessionId,
        kind: SessionKind.quiz,
        courseId: quiz.courseId,
        courseName: courseName,
        currentIndex: answered,
        total: quiz.numberOfQuestions,
        resumePosition: quiz.currentQuestionIndex + 1,
      );
    }
    final courseName = await _courseName(uid, flashcard.courseId);
    return InProgressSession(
      sessionId: flashcard.sessionId,
      kind: SessionKind.flashcard,
      courseId: flashcard.courseId,
      courseName: courseName,
      // No per-card reviewed count exists yet, so currentFlashcardIndex is
      // the best available progress number for now.
      currentIndex: flashcard.currentFlashcardIndex,
      total: flashcard.numberOfFlashcards,
      resumePosition: flashcard.currentFlashcardIndex + 1,
    );
  }

  /// Counts how many questions in [sessionId] already have a student
  /// answer.
  Future<int> _countAnsweredQuestions(String uid, String sessionId) async {
    // Fetch the session's question documents.
    final snap = await _firestore
        .collection('users')
        .doc(uid)
        .collection('quizSessions')
        .doc(sessionId)
        .collection('questions')
        .get();
    // Count how many have a non-null student answer.
    return snap.docs
        .map(Question.fromFirestore)
        .where((q) => q.studentAnswer != null)
        .length;
  }

  /// Looks up a course's name, or `'Unknown course'` if it no longer
  /// exists.
  Future<String> _courseName(String uid, String courseId) async {
    final doc = await _firestore
        .collection('users')
        .doc(uid)
        .collection('courses')
        .doc(courseId)
        .get();
    if (!doc.exists) return 'Unknown course';
    return Course.fromFirestore(doc).courseName;
  }

  /// Returns every course belonging to the student.
  Future<List<Course>> fetchCourses(String uid) async {
    final snap = await _firestore
        .collection('users')
        .doc(uid)
        .collection('courses')
        .get();
    return snap.docs.map(Course.fromFirestore).toList();
  }

  /// Returns every not-yet-started event in the next [kUpcomingWindowDays]
  /// days, soonest first, with course names resolved. Used by the Home
  /// screen's Upcoming section. The query only narrows by day, so events
  /// that already started today are removed afterwards in Dart.
  Future<List<UpcomingEventView>> fetchUpcomingEvents(
    String uid, {
    DateTime? now,
  }) async {
    // Work out today and the end of the upcoming window.
    final effectiveNow = now ?? DateTime.now();
    final today = dateOnly(effectiveNow);
    final windowEnd = today.add(const Duration(days: kUpcomingWindowDays));
    // Fetch events whose date falls inside that window.
    final snap = await _firestore
        .collection('users')
        .doc(uid)
        .collection('events')
        .where('eventDate', isGreaterThanOrEqualTo: Timestamp.fromDate(today))
        .where('eventDate', isLessThan: Timestamp.fromDate(windowEnd))
        .orderBy('eventDate')
        .limit(kUpcomingSafetyCap)
        .get();

    // Keep only the events that haven't started yet, soonest first.
    final events = snap.docs.map(CalendarEvent.fromFirestore).toList();
    final upcoming = notYetStartedUpcoming(events, now: effectiveNow);
    // Collects each event paired with its resolved course name.
    final views = <UpcomingEventView>[];
    for (final event in upcoming) {
      // Look up the event's course name, if it has one.
      final courseName = event.courseId == null
          ? null
          : await _courseName(uid, event.courseId!);
      views.add(UpcomingEventView(event: event, courseName: courseName));
    }
    return views;
  }
}
