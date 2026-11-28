import 'package:flutter/material.dart';

import '../../../widgets/save_and_leave_sheet.dart';

/// Shows the shared "Leave this session?" sheet for the Flashcards Flip
/// Deck, supplying Flashcards' own progress wording. "Save and leave"
/// closes the sheet itself before calling [onSaveAndLeave], since the
/// shared sheet's buttons never pop on their own.
Future<void> showSaveAndLeaveSheet(
  BuildContext context, {
  required int reviewedCount,
  required int total,
  required VoidCallback onSaveAndLeave,
}) {
  return showSaveAndLeaveSheetModal<void>(
    context,
    body: 'You have marked $reviewedCount of $total so far. We will keep '
        'this session so you can pick it up where you left off.',
    onSaveAndLeave: () {
      Navigator.of(context).pop();
      onSaveAndLeave();
    },
    onKeepGoing: () => Navigator.of(context).pop(),
  );
}
