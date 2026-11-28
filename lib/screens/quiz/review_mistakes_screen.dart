import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/question.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/draggable_overflow_text.dart';
import '../../widgets/status_bar_style.dart';
import 'widgets/quiz_icon_button.dart';

/// A mistake paired with its 1-based position in the full, unfiltered
/// question list the session was played in, not its position within the
/// mistakes list itself. "QUESTION 4" always means the 4th question of
/// the session, even if it is the first or only mistake shown here.
typedef NumberedQuestion = ({Question question, int number});

/// Exam mode's accordion list of wrong answers: question, the student's
/// own pick, and (on expand) the correct answer plus its explanation and
/// source. Opened only from `performance_summary_screen.dart`'s "Review
/// mistakes" button, shown for a completed Exam-mode session that has
/// mistakes.
class ReviewMistakesScreen extends StatefulWidget {
  /// Builds the screen for [mistakes] out of [totalQuestions] total.
  const ReviewMistakesScreen({
    super.key,
    required this.mistakes,
    required this.totalQuestions,
  });

  /// The wrong answers to show.
  final List<NumberedQuestion> mistakes;

  /// Total questions in the session these mistakes came from. The count
  /// label reads "N wrong out of {totalQuestions}", not out of the
  /// mistakes list itself.
  final int totalQuestions;

  @override
  State<ReviewMistakesScreen> createState() => _ReviewMistakesScreenState();
}

/// Tracks which mistake cards are expanded.
class _ReviewMistakesScreenState extends State<ReviewMistakesScreen> {
  /// The question IDs of the currently expanded cards.
  final Set<String> _open = {};

  /// Builds the header and the list of mistake cards, or an empty message
  /// when there are none.
  @override
  Widget build(BuildContext context) {
    final count = widget.mistakes.length;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: statusBarStyleFor(AppColors.navy),
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
                decoration: const BoxDecoration(
                  color: AppColors.navy,
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(28),
                  ),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Row(
                    children: [
                      QuizIconButton(
                        icon: Icons.arrow_back,
                        semanticLabel: 'Back',
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Your mistakes',
                              style: AppTypography.quizHeaderTitle.copyWith(
                                fontSize: 22,
                              ),
                            ),
                            Text(
                              count == 1
                                  ? '1 wrong out of ${widget.totalQuestions}'
                                  : '$count wrong out of ${widget.totalQuestions}',
                              style: AppTypography.quizHeaderMeta,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: widget.mistakes.isEmpty
                    ? Center(
                        child: Text(
                          'No mistakes to review.',
                          style: AppTypography.quizEmptyTitle,
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(22, 12, 22, 16),
                        itemCount: widget.mistakes.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final q = widget.mistakes[index].question;
                          final number = widget.mistakes[index].number;
                          final open = _open.contains(q.questionId);
                          return _MistakeCard(
                            number: number,
                            question: q,
                            open: open,
                            onToggle: () => setState(() {
                              if (open) {
                                _open.remove(q.questionId);
                              } else {
                                _open.add(q.questionId);
                              }
                            }),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One mistake's card: the question, the student's pick, and (when
/// [open]) the correct answer, explanation, and source location.
class _MistakeCard extends StatelessWidget {
  /// Builds the card for [question], expanded when [open] is true.
  const _MistakeCard({
    required this.number,
    required this.question,
    required this.open,
    required this.onToggle,
  });

  /// This question's 1-based position in the full session, not its
  /// position in the mistakes list.
  final int number;

  /// The missed question.
  final Question question;

  /// Whether the correct answer and explanation are shown.
  final bool open;

  /// Called to expand or collapse the card.
  final VoidCallback onToggle;

  /// Builds the question badge and text, the student's pick, and (when
  /// [open]) the correct answer, explanation, and source strip.
  @override
  Widget build(BuildContext context) {
    final chose = question.studentAnswer == null
        ? 'You left this one blank'
        : 'You chose: ${question.studentAnswer}';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.cardTint, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.errorBannerBackground,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              'QUESTION $number',
              style: AppTypography.quizBadge.copyWith(
                color: AppColors.errorBannerBody,
              ),
            ),
          ),
          const SizedBox(height: 11),
          Text(
            question.questionText,
            style: AppTypography.quizCardTitle.copyWith(fontSize: 16),
          ),
          const SizedBox(height: 11),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: AppColors.errorBackground,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppColors.red,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    chose,
                    style: AppTypography.quizOption(
                      FontWeight.w900,
                      color: AppColors.errorBannerHeading,
                    ).copyWith(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          if (open) ...[
            const SizedBox(height: 11),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                color: AppColors.successBackground,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: AppColors.success,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Correct: ${question.correctAnswer}',
                      style: AppTypography.quizOption(
                        FontWeight.w900,
                        color: AppColors.successDark,
                      ).copyWith(fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 11),
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: AppColors.surfaceMuted,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('EXPLANATION', style: AppTypography.quizPanelLabel()),
                  const SizedBox(height: 5),
                  Text(
                    question.explanation,
                    style: AppTypography.quizPanelBody.copyWith(fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 11),
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(
                color: AppColors.navy,
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        width: 34,
                        alignment: Alignment.center,
                        color: Colors.white.withValues(alpha: 0.1),
                        child: const Icon(
                          Icons.menu_book_outlined,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'FIND IT IN YOUR MATERIAL',
                                style: AppTypography.quizPanelLabel(
                                  color: Colors.white.withValues(alpha: 0.55),
                                ),
                              ),
                              const SizedBox(height: 2),
                              DraggableOverflowText(
                                text: question.sourceLocation,
                                style: AppTypography.quizSourceValue.copyWith(
                                  fontSize: 12,
                                ),
                                fadeColor: AppColors.navy,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 11),
          AppButton(
            label: open ? 'Hide details' : 'Show the answer',
            onPressed: onToggle,
            height: 44,
            borderRadius: 14,
            shadowColor: AppColors.navy.withValues(alpha: 0.10),
          ),
        ],
      ),
    );
  }
}
