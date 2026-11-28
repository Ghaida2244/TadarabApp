import 'package:flutter/widgets.dart';

/// Route name given to the pushed `QuizSessionsScreen`, so a screen deep
/// in the Quiz stack can return straight to it with [popToQuizSessions]
/// regardless of how many screens are stacked above.
const String quizSessionsRouteName = 'quiz-sessions';

/// Pops back to the route named [quizSessionsRouteName], or to the first
/// route in the stack if no route has that name — keeps this safe to
/// call from a screen pumped standalone in a widget test, where there is
/// no such named route beneath it.
void popToQuizSessions(BuildContext context) {
  Navigator.of(
    context,
  ).popUntil((route) => route.settings.name == quizSessionsRouteName || route.isFirst);
}

/// Drives `QuizSessionsScreen`'s reload-on-return.
///
/// Not driven by chaining `.then()` off the `Navigator.push` that opened
/// Setup: `pushReplacement` (used by the Setup -> Play -> Summary flow)
/// completes the *replaced* route's own "popped" future immediately, at
/// replacement time, not when the student is actually done. That would
/// make the original push's `.then(reload)` fire right after quiz
/// generation, before any question is answered, and never fire again for
/// the rest of that quiz's lifecycle.
///
/// A `RouteObserver` does not have this problem: `didPopNext` fires from
/// the Navigator's actual route-visibility transitions, so it reliably
/// reflects that the student is genuinely back on this screen, no matter
/// how many `push`/`pushReplacement`/`popUntil` steps happened in
/// between. Registered on the app's `MaterialApp` in `main.dart`; a
/// screen that wants to reload on return subscribes to it with
/// `RouteAware` (see `QuizSessionsScreen`).
final RouteObserver<PageRoute<dynamic>> quizSessionsRouteObserver =
    RouteObserver<PageRoute<dynamic>>();
