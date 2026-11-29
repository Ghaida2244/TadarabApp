import 'package:flutter/material.dart';

import '../../../models/flashcard.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_button.dart';
import '../widgets/flashcard_card.dart';
import '../widgets/header_circle_button.dart';
import '../widgets/progress_pips.dart';

/// A read-only browse of a session's "Needs Review" flashcards, in
/// whatever order the caller hands them in. Opened only from
/// `FlashcardPerformanceSummaryScreen`'s "Review now" button, which
/// shuffles the cards fresh on each open. Makes no writes.
class FlashcardReviewPassScreen extends StatefulWidget {
  /// Builds the screen with [flashcards] to browse.
  const FlashcardReviewPassScreen({super.key, required this.flashcards});

  /// The cards to browse, already filtered to needs-review. Order is
  /// the caller's choice, not necessarily stored order.
  final List<Flashcard> flashcards;

  @override
  State<FlashcardReviewPassScreen> createState() =>
      _FlashcardReviewPassScreenState();
}

/// Holds [FlashcardReviewPassScreen]'s current card index and flip state.
class _FlashcardReviewPassScreenState extends State<FlashcardReviewPassScreen> {
  /// The currently shown card's position.
  int _index = 0;

  /// Whether the current card's back face is showing.
  bool _flipped = false;

  /// Whether the current card is the last one.
  bool get _isLast => _index == widget.flashcards.length - 1;

  /// Moves back one card, un-flipping it.
  void _goPrevious() {
    if (_index == 0) return;
    setState(() {
      _index -= 1;
      _flipped = false;
    });
  }

  /// Moves to the next card, or closes the screen on the last one.
  void _goNext() {
    if (_isLast) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _index += 1;
      _flipped = false;
    });
  }

  /// Builds the navy header, the flip card, and the Next/Previous buttons.
  @override
  Widget build(BuildContext context) {
    final total = widget.flashcards.length;
    final flashcard = widget.flashcards[_index];

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
            color: AppColors.navy,
            child: SafeArea(
              bottom: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      HeaderCircleButton(
                        icon: Icons.close,
                        size: 34,
                        iconSize: 15,
                        onTap: () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Card ${_index + 1} of $total',
                          style: const TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const Text(
                        'Review',
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: Color(0x99FFFFFF), // white @ 60% alpha
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 13),
                  ProgressPips(
                    total: total,
                    currentIndex: _index,
                    statuses: widget.flashcards
                        .map((f) => f.reviewStatus)
                        .toList(),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Center(
                child: FlashcardCard(
                  frontText: flashcard.frontText,
                  backText: flashcard.backText,
                  sourceLocation: flashcard.sourceLocation,
                  flipped: _flipped,
                  onTap: () => setState(() => _flipped = !_flipped),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 26),
            child: Column(
              children: [
                AppButton(
                  label: _isLast ? 'Done reviewing' : 'Next',
                  variant: AppButtonVariant.accent,
                  height: 54,
                  shadowColor: AppColors.redShadow.withValues(alpha: 0.6),
                  onPressed: _goNext,
                ),
                if (total > 1) ...[
                  const SizedBox(height: 10),
                  AppButton(
                    label: 'Previous',
                    variant: AppButtonVariant.outlinedNeutral,
                    height: 50,
                    activeBorderColor: AppColors.navy.withValues(alpha: 0.32),
                    activeTextColor: AppColors.navy,
                    activeShadowColor: AppColors.navy.withValues(alpha: 0.10),
                    onPressed: _index == 0 ? null : _goPrevious,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
