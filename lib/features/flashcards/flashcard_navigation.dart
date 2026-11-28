import 'package:flutter/widgets.dart';

/// The route name given to the pushed Flashcard Sessions screen, so a
/// deeper Flashcards screen's "Back to sessions" action can return
/// straight to it regardless of how many screens are stacked above.
const String flashcardSessionsRouteName = 'flashcard-sessions';

/// Pops back to the Flashcard sessions list. Falls back to the first
/// route in the stack when no route is named [flashcardSessionsRouteName],
/// so this stays safe to call from a screen pumped standalone in a
/// widget test, or reached via a path with no Sessions screen beneath it.
void popToFlashcardSessions(BuildContext context) {
  // Pop until the named Sessions route, or the stack's first route.
  Navigator.of(context).popUntil(
    (route) =>
        route.settings.name == flashcardSessionsRouteName || route.isFirst,
  );
}
