import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tadarab_app/models/calendar_event.dart';
import 'package:tadarab_app/models/course.dart';
import 'package:tadarab_app/services/calendar_service.dart';
import 'package:tadarab_app/services/courses_service.dart';

import '../helpers/fake_reminder_scheduler.dart';

/// A Firestore whose batches always fail to commit — the only way to force
/// [CalendarService.deleteEventsForCourse]'s batch-delete to fail, since
/// fake_cloud_firestore can't inject an exception on a rebuilt `.where()`
/// query's `.get()` (same technique `calendar_service_test.dart` uses for
/// its own equivalent test).
class _FailingBatchFirestore extends FakeFirebaseFirestore {
  @override
  WriteBatch batch() => _FailingBatch();
}

class _FailingBatch implements WriteBatch {
  @override
  void delete(DocumentReference document) {}

  @override
  Future<void> commit() async =>
      throw FirebaseException(plugin: 'cloud_firestore');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late FakeFirebaseFirestore firestore;
  late FakeReminderScheduler reminders;
  late CalendarService calendarService;
  late CoursesService coursesService;

  CollectionReference<Map<String, dynamic>> coursesRef(
    FirebaseFirestore fs,
    String uid,
  ) => fs.collection('users').doc(uid).collection('courses');

  CollectionReference<Map<String, dynamic>> eventsRef(
    FirebaseFirestore fs,
    String uid,
  ) => fs.collection('users').doc(uid).collection('events');

  CollectionReference<Map<String, dynamic>> quizSessionsRef(
    FirebaseFirestore fs,
    String uid,
  ) => fs.collection('users').doc(uid).collection('quizSessions');

  CollectionReference<Map<String, dynamic>> flashcardSessionsRef(
    FirebaseFirestore fs,
    String uid,
  ) => fs.collection('users').doc(uid).collection('flashcardSessions');

  Future<void> seedCourse(
    FirebaseFirestore fs,
    String uid,
    String courseId,
  ) => coursesRef(fs, uid).doc(courseId).set(
    Course(
      courseId: courseId,
      courseName: 'Course $courseId',
      color: '#16A34A',
      email: 'student@example.com',
    ).toFirestore(),
  );

  Future<String> seedEvent(
    FirebaseFirestore fs, {
    required String uid,
    String? courseId,
  }) async {
    final ref = await eventsRef(fs, uid).add(
      CalendarEvent(
        eventId: '',
        eventName: 'E',
        eventDate: DateTime(2026, 5, 14),
        eventTime: '12:00',
        email: 'student@example.com',
        courseId: courseId,
      ).toFirestore(),
    );
    return ref.id;
  }

  // Seeds a quiz session with [questionCount] question documents. The
  // session document itself only needs `courseId`: `deleteCourse` never
  // parses it into a `QuizSession`, only reads its reference.
  Future<String> seedQuizSession(
    FirebaseFirestore fs, {
    required String uid,
    required String courseId,
    int questionCount = 0,
  }) async {
    final ref = await quizSessionsRef(
      fs,
      uid,
    ).add({'courseId': courseId});
    for (var i = 0; i < questionCount; i++) {
      await ref.collection('questions').add({'questionText': 'Q$i'});
    }
    return ref.id;
  }

  // Seeds a flashcard session with [flashcardCount] flashcard documents.
  Future<String> seedFlashcardSession(
    FirebaseFirestore fs, {
    required String uid,
    required String courseId,
    int flashcardCount = 0,
  }) async {
    final ref = await flashcardSessionsRef(
      fs,
      uid,
    ).add({'courseId': courseId});
    for (var i = 0; i < flashcardCount; i++) {
      await ref.collection('flashcards').add({'frontText': 'F$i'});
    }
    return ref.id;
  }

  setUp(() {
    firestore = FakeFirebaseFirestore();
    reminders = FakeReminderScheduler();
    calendarService = CalendarService(
      firestore: firestore,
      reminderScheduler: reminders,
    );
    coursesService = CoursesService(
      firestore: firestore,
      calendarService: calendarService,
    );
  });

  group('deleteCourse', () {
    test(
      'removes the course\'s events, cancels their reminders, and deletes '
      'the course itself',
      () async {
        await seedCourse(firestore, 'uid-1', 'c1');
        final e1 = await seedEvent(firestore, uid: 'uid-1', courseId: 'c1');
        final e2 = await seedEvent(firestore, uid: 'uid-1', courseId: 'c1');

        await coursesService.deleteCourse('uid-1', 'c1');

        expect(
          (await coursesRef(firestore, 'uid-1').doc('c1').get()).exists,
          isFalse,
        );
        expect((await eventsRef(firestore, 'uid-1').get()).docs, isEmpty);
        expect(reminders.cancelled, unorderedEquals([e1, e2]));
      },
    );

    test(
      'leaves events of other courses and standalone events untouched',
      () async {
        await seedCourse(firestore, 'uid-1', 'c1');
        await seedCourse(firestore, 'uid-1', 'c2');
        final otherCourse = await seedEvent(
          firestore,
          uid: 'uid-1',
          courseId: 'c2',
        );
        final standalone = await seedEvent(firestore, uid: 'uid-1');
        await seedEvent(firestore, uid: 'uid-1', courseId: 'c1');

        await coursesService.deleteCourse('uid-1', 'c1');

        final remaining = (await eventsRef(
          firestore,
          'uid-1',
        ).get()).docs.map((d) => d.id);
        expect(remaining, unorderedEquals([otherCourse, standalone]));
        expect(reminders.cancelled, isNot(contains(otherCourse)));
        expect(reminders.cancelled, isNot(contains(standalone)));
      },
    );

    test(
      'never touches another student\'s events with the same course ID',
      () async {
        await seedCourse(firestore, 'uid-1', 'c1');
        final someoneElses = await seedEvent(
          firestore,
          uid: 'uid-2',
          courseId: 'c1',
        );

        await coursesService.deleteCourse('uid-1', 'c1');

        final theirs = (await eventsRef(
          firestore,
          'uid-2',
        ).get()).docs.map((d) => d.id);
        expect(theirs, [someoneElses]);
        expect(reminders.cancelled, isEmpty);
      },
    );

    test(
      'a failure deleting events leaves the course and its events exactly '
      'as they were',
      () async {
        final failingFirestore = _FailingBatchFirestore();
        final failingCalendarService = CalendarService(
          firestore: failingFirestore,
          reminderScheduler: reminders,
        );
        final failingCoursesService = CoursesService(
          firestore: failingFirestore,
          calendarService: failingCalendarService,
        );
        await seedCourse(failingFirestore, 'uid-1', 'c1');
        final eventId = await seedEvent(
          failingFirestore,
          uid: 'uid-1',
          courseId: 'c1',
        );

        await expectLater(
          failingCoursesService.deleteCourse('uid-1', 'c1'),
          throwsA(isA<CoursesFailure>()),
        );

        // Nothing was deleted: the course delete never ran.
        expect(
          (await coursesRef(failingFirestore, 'uid-1').doc('c1').get()).exists,
          isTrue,
        );
        expect(
          (await eventsRef(failingFirestore, 'uid-1').doc(eventId).get()).exists,
          isTrue,
        );
        // The event still exists, so its reminder must still fire.
        expect(reminders.cancelled, isEmpty);
      },
    );
  });

  /// Covers deleteCourse's quiz- and flashcard-session cleanup: a deleted
  /// course's sessions (and their questions or flashcards) go with it,
  /// other courses' sessions survive, a course with none still deletes,
  /// and a failed session delete leaves the course in place.
  group('deleteCourse sessions', () {
    test(
      'deletes the course\'s quiz and flashcard sessions, with their '
      'questions and flashcards',
      () async {
        // Arrange: a course with one quiz session (two questions) and one
        // flashcard session (two flashcards).
        await seedCourse(firestore, 'uid-1', 'c1');
        final quizId = await seedQuizSession(
          firestore,
          uid: 'uid-1',
          courseId: 'c1',
          questionCount: 2,
        );
        final flashcardId = await seedFlashcardSession(
          firestore,
          uid: 'uid-1',
          courseId: 'c1',
          flashcardCount: 2,
        );

        // Act.
        await coursesService.deleteCourse('uid-1', 'c1');

        // Assert: the sessions and their subcollection documents are gone.
        expect(
          (await quizSessionsRef(
            firestore,
            'uid-1',
          ).doc(quizId).get()).exists,
          isFalse,
        );
        expect(
          (await quizSessionsRef(firestore, 'uid-1')
              .doc(quizId)
              .collection('questions')
              .get()).docs,
          isEmpty,
        );
        expect(
          (await flashcardSessionsRef(
            firestore,
            'uid-1',
          ).doc(flashcardId).get()).exists,
          isFalse,
        );
        expect(
          (await flashcardSessionsRef(firestore, 'uid-1')
              .doc(flashcardId)
              .collection('flashcards')
              .get()).docs,
          isEmpty,
        );
      },
    );

    test(
      'leaves quiz and flashcard sessions of other courses untouched',
      () async {
        // Arrange: two courses, each with its own quiz and flashcard
        // session.
        await seedCourse(firestore, 'uid-1', 'c1');
        await seedCourse(firestore, 'uid-1', 'c2');
        final otherQuiz = await seedQuizSession(
          firestore,
          uid: 'uid-1',
          courseId: 'c2',
        );
        final otherFlashcard = await seedFlashcardSession(
          firestore,
          uid: 'uid-1',
          courseId: 'c2',
        );
        await seedQuizSession(firestore, uid: 'uid-1', courseId: 'c1');
        await seedFlashcardSession(firestore, uid: 'uid-1', courseId: 'c1');

        // Act.
        await coursesService.deleteCourse('uid-1', 'c1');

        // Assert: c2's sessions are untouched.
        expect(
          (await quizSessionsRef(
            firestore,
            'uid-1',
          ).doc(otherQuiz).get()).exists,
          isTrue,
        );
        expect(
          (await flashcardSessionsRef(
            firestore,
            'uid-1',
          ).doc(otherFlashcard).get()).exists,
          isTrue,
        );
      },
    );

    test('deletes normally when the course has no sessions', () async {
      // Arrange: a course with no quiz or flashcard sessions at all.
      await seedCourse(firestore, 'uid-1', 'c1');

      // Act.
      await coursesService.deleteCourse('uid-1', 'c1');

      // Assert: the course is still deleted, with nothing left to fail on.
      expect(
        (await coursesRef(firestore, 'uid-1').doc('c1').get()).exists,
        isFalse,
      );
    });

    test(
      'a failure deleting sessions leaves the course and its sessions '
      'exactly as they were',
      () async {
        // Arrange: no calendar events, so the earlier events step commits
        // no batch of its own — the first batch this failing Firestore
        // sees is the sessions delete.
        final failingFirestore = _FailingBatchFirestore();
        final failingCoursesService = CoursesService(
          firestore: failingFirestore,
          calendarService: CalendarService(
            firestore: failingFirestore,
            reminderScheduler: reminders,
          ),
        );
        await seedCourse(failingFirestore, 'uid-1', 'c1');
        final quizId = await seedQuizSession(
          failingFirestore,
          uid: 'uid-1',
          courseId: 'c1',
        );

        // Act and assert: the delete fails.
        await expectLater(
          failingCoursesService.deleteCourse('uid-1', 'c1'),
          throwsA(isA<CoursesFailure>()),
        );

        // Assert: the course and its session are both left in place.
        expect(
          (await coursesRef(failingFirestore, 'uid-1').doc('c1').get()).exists,
          isTrue,
        );
        expect(
          (await quizSessionsRef(
            failingFirestore,
            'uid-1',
          ).doc(quizId).get()).exists,
          isTrue,
        );
      },
    );
  });
}
