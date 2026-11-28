import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_button.dart';

/// The "Leave this session?" confirmation sheet shown when a student
/// exits mid-session, shared by Quiz and Flashcards so neither drifts
/// from the other. Title, colors, spacing and button sizes are fixed
/// here; only [body] and the two callbacks vary per caller. Neither
/// button pops the sheet itself; that is each caller's own job through
/// its own callback.
class SaveAndLeaveSheet extends StatelessWidget {
  /// Builds the sheet's content.
  const SaveAndLeaveSheet({
    super.key,
    required this.body,
    required this.onSaveAndLeave,
    required this.onKeepGoing,
  });

  /// The progress line shown under the title, e.g. "You have answered 3
  /// of 10 so far. We will keep this session so you can pick it up where
  /// you left off."
  final String body;

  /// Called when "Save and leave" is tapped.
  final VoidCallback onSaveAndLeave;

  /// Called when "Keep going" is tapped.
  final VoidCallback onKeepGoing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: AppColors.borderLight,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 13),
          Text('Leave this session?', style: AppTypography.quizDialogTitle),
          const SizedBox(height: 8),
          Text(body, style: AppTypography.quizEmptyBody),
          const SizedBox(height: 16),
          AppButton(
            label: 'Save and leave',
            onPressed: onSaveAndLeave,
            height: 52,
            shadowColor: AppColors.navy.withValues(alpha: 0.10),
          ),
          const SizedBox(height: 10),
          AppButton(
            label: 'Keep going',
            variant: AppButtonVariant.outlinedNeutral,
            height: 48,
            activeBorderColor: AppColors.navy.withValues(alpha: 0.32),
            activeTextColor: AppColors.navy,
            activeShadowColor: AppColors.navy.withValues(alpha: 0.10),
            onPressed: onKeepGoing,
          ),
        ],
      ),
    );
  }
}

/// Shows [SaveAndLeaveSheet] as a modal bottom sheet, transparent-backed
/// so the sheet's own white rounded-top background is the only one
/// drawn. Called by `quiz_play_screen.dart` directly, and by
/// `flashcard_flip_deck_screen.dart` through a wrapper in
/// `lib/features/flashcards/widgets/save_and_leave_sheet.dart`.
Future<T?> showSaveAndLeaveSheetModal<T>(
  BuildContext context, {
  required String body,
  required VoidCallback onSaveAndLeave,
  required VoidCallback onKeepGoing,
}) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (context) => SaveAndLeaveSheet(
      body: body,
      onSaveAndLeave: onSaveAndLeave,
      onKeepGoing: onKeepGoing,
    ),
  );
}
