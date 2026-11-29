import 'package:flutter/material.dart';

import '../../../services/home_data_service.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_button.dart';

/// The card below Today's Progress: resumes an incomplete session when
/// [inProgress] is set, otherwise offers to start a new quiz or flashcard
/// set. [inProgress] comes from `HomeDataService.fetchInProgressSession`,
/// which reads the newest unfinished session across the student's quiz and
/// flashcard sessions.
class ContinueOrStartCard extends StatelessWidget {
  /// Builds the card for [inProgress] (null when nothing is unfinished).
  const ContinueOrStartCard({
    super.key,
    required this.inProgress,
    required this.onResume,
    required this.onNewQuiz,
    required this.onNewFlashcards,
  });

  /// The session to offer resuming, or null to show the "start a new
  /// session" layout instead.
  final InProgressSession? inProgress;

  /// Called when the resume button is tapped.
  final VoidCallback onResume;

  /// Called when "New Quiz" is tapped.
  final VoidCallback onNewQuiz;

  /// Called when "New Flashcards" is tapped.
  final VoidCallback onNewFlashcards;

  /// Builds the resume layout when [inProgress] is set, otherwise the
  /// "start a new session" layout.
  @override
  Widget build(BuildContext context) {
    final session = inProgress;
    if (session != null) {
      final kindLabel = session.kind == SessionKind.quiz
          ? 'Quiz'
          : 'Flashcards';
      // Wording matches the Quiz Sessions screen exactly (not just the
      // same numbers) — a bare "3/8" is ambiguous about what's being
      // counted; "3 of 8 answered" isn't.
      final countLabel = session.kind == SessionKind.quiz
          ? '${session.currentIndex} of ${session.total} answered'
          : '${session.currentIndex} of ${session.total} reviewed';
      final resumeLabel = session.kind == SessionKind.quiz
          ? 'Resume at question ${session.resumePosition}'
          : 'Resume at card ${session.resumePosition}';
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.errorBannerBackground,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: AppColors.red.withValues(alpha: 0.18),
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Pick up where you left off',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: AppColors.errorBannerBody,
                  ),
                ),
                Flexible(
                  child: Text(
                    countLabel,
                    textAlign: TextAlign.right,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: AppColors.errorBannerBody,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              '${session.courseName} — $kindLabel',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                height: 1.2,
                color: AppColors.navy,
              ),
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                minHeight: 10,
                value: session.total == 0
                    ? 0
                    : session.currentIndex / session.total,
                backgroundColor: AppColors.red.withValues(alpha: 0.2),
                valueColor: const AlwaysStoppedAnimation(AppColors.red),
              ),
            ),
            const SizedBox(height: 14),
            AppButton(
              label: resumeLabel,
              variant: AppButtonVariant.accent,
              height: 52,
              onPressed: onResume,
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.08),
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Nothing in progress',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Start a new session',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              height: 1.25,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'New Quiz',
                  variant: AppButtonVariant.accent,
                  height: 52,
                  onPressed: onNewQuiz,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton(
                  label: 'New Flashcards',
                  variant: AppButtonVariant.outlinedBrand,
                  height: 52,
                  borderColor: AppColors.borderLight,
                  shadowColor: AppColors.navy.withValues(alpha: 0.1),
                  onPressed: onNewFlashcards,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
