import 'package:flutter/material.dart';

import '../../../models/enums.dart';
import '../../../models/flashcard.dart';
import '../../../services/flashcard_session_service.dart';
import '../../../theme/app_theme.dart';
import '../logic/flashcard_logic.dart';
import '../widgets/flashcard_card.dart';
import '../widgets/header_circle_button.dart';
import '../widgets/progress_pips.dart';
import '../widgets/save_and_leave_sheet.dart';
import 'flashcard_performance_summary_screen.dart';

/// Studies a deck card by card, rating each as known or needs review.
/// Also used to resume an in-progress session and to study a fresh
/// Retake — both just supply different initial values. Opened from
/// `home_screen.dart`, `flashcard_setup_screen.dart`, and
/// `flashcard_sessions_screen.dart`.
class FlashcardFlipDeckScreen extends StatefulWidget {
  /// Builds the screen for the deck and starting position given.
  const FlashcardFlipDeckScreen({
    super.key,
    required this.uid,
    required this.courseId,
    required this.sessionId,
    required this.initialFlashcards,
    required this.initialIndex,
    required this.initialKnownCount,
    required this.initialNeedsReviewCount,
    this.service,
  });

  /// The signed-in student's ID.
  final String uid;

  /// The session's course.
  final String courseId;

  /// The session being studied.
  final String sessionId;

  /// The deck's cards, in the order to study them.
  final List<Flashcard> initialFlashcards;

  /// The card to open on, for resuming.
  final int initialIndex;

  /// The known-count to resume from.
  final int initialKnownCount;

  /// The needs-review-count to resume from.
  final int initialNeedsReviewCount;

  /// Overridable for tests; defaults to the real Firebase-backed service.
  final FlashcardSessionService? service;

  @override
  State<FlashcardFlipDeckScreen> createState() =>
      _FlashcardFlipDeckScreenState();
}

/// Holds [FlashcardFlipDeckScreen]'s deck, running counts, and flip state.
class _FlashcardFlipDeckScreenState extends State<FlashcardFlipDeckScreen> {
  /// The service actually used, resolved once from [FlashcardFlipDeckScreen.service]
  /// or built fresh for this course.
  late final FlashcardSessionService _service =
      widget.service ??
      FlashcardSessionService(uid: widget.uid, courseId: widget.courseId);

  /// The deck's current cards, updated as each is rated.
  late List<Flashcard> _flashcards = widget.initialFlashcards;

  /// The card currently shown.
  late int _currentIndex = widget.initialIndex;

  /// The running known tally.
  late int _knownCount = widget.initialKnownCount;

  /// The running needs-review tally.
  late int _needsReviewCount = widget.initialNeedsReviewCount;

  /// Whether the current card's back face is showing.
  bool _flipped = false;

  /// How many cards are in the deck.
  int get _total => _flashcards.length;

  /// Whether the current card is the last one.
  bool get _isLastCard => _currentIndex == _total - 1;

  /// Toggles whether the current card shows its back.
  void _flip() => setState(() => _flipped = !_flipped);

  /// Records [status] for the current card and advances to the next one.
  /// On the last card this completes the session and opens the
  /// Performance Summary; otherwise it saves the in-progress rating so
  /// the session can be resumed later.
  Future<void> _rate(ReviewStatus status) async {
    final flashcard = _flashcards[_currentIndex];
    final newKnownCount =
        _knownCount + (status == ReviewStatus.knowIt ? 1 : 0);
    final newNeedsReviewCount =
        _needsReviewCount + (status == ReviewStatus.needsReview ? 1 : 0);
    final isLast = _isLastCard;

    setState(() {
      _flashcards = [
        for (var i = 0; i < _flashcards.length; i++)
          if (i == _currentIndex)
            _flashcards[i].copyWith(reviewStatus: () => status)
          else
            _flashcards[i],
      ];
      _knownCount = newKnownCount;
      _needsReviewCount = newNeedsReviewCount;
      if (!isLast) {
        _currentIndex += 1;
        _flipped = false;
      }
    });

    if (isLast) {
      final completedAt = DateTime.now();
      await _service.completeSession(
        sessionId: widget.sessionId,
        flashcardId: flashcard.flashcardId,
        status: status,
        finalIndex: _currentIndex,
        knownCount: newKnownCount,
        needsReviewCount: newNeedsReviewCount,
        completedAt: completedAt,
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => FlashcardPerformanceSummaryScreen(
            uid: widget.uid,
            courseId: widget.courseId,
            sessionId: widget.sessionId,
            knownCount: newKnownCount,
            needsReviewCount: newNeedsReviewCount,
            earnedPoints: calculateEarnedPoints(knownCount: newKnownCount),
            service: _service,
          ),
        ),
      );
    } else {
      await _service.markFlashcard(
        sessionId: widget.sessionId,
        flashcardId: flashcard.flashcardId,
        status: status,
        currentFlashcardIndex: _currentIndex,
        knownCount: newKnownCount,
        needsReviewCount: newNeedsReviewCount,
      );
    }
  }

  /// Opens the "Leave this session?" sheet, showing how many cards have
  /// been rated so far.
  void _openSaveAndLeave() {
    showSaveAndLeaveSheet(
      context,
      reviewedCount: _knownCount + _needsReviewCount,
      total: _total,
      onSaveAndLeave: () => Navigator.of(context).pop(),
    );
  }

  /// Builds the header, the flip card, and (once flipped) the two
  /// verdict buttons.
  @override
  Widget build(BuildContext context) {
    final flashcard = _flashcards[_currentIndex];
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          // The header has no bottom radius, unlike Sessions/Setup's
          // rounded-bottom navy headers.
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
                        onTap: _openSaveAndLeave,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Card ${_currentIndex + 1} of $_total',
                          style: const TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const Text(
                        'Flashcards',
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
                    total: _total,
                    currentIndex: _currentIndex,
                    statuses: _flashcards.map((f) => f.reviewStatus).toList(),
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
                  onTap: _flip,
                ),
              ),
            ),
          ),
          if (_flipped)
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 26),
              child: Row(
                children: [
                  Expanded(
                    child: _VerdictButton(
                      label: 'Need review',
                      icon: Icons.replay,
                      background: Colors.white,
                      ink: const Color(0xFFA8141B),
                      borderColor: AppColors.red,
                      shadowColor: AppColors.red.withValues(alpha: 0.22),
                      onTap: () => _rate(ReviewStatus.needsReview),
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: _VerdictButton(
                      label: 'I know it',
                      icon: Icons.check,
                      background: AppColors.success,
                      ink: Colors.white,
                      shadowColor: AppColors.successDark.withValues(alpha: 0.6),
                      onTap: () => _rate(ReviewStatus.knowIt),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// A hard-coded-color pressable button for the "I know it"/"Need review"
/// verdicts. Not built on the shared `AppButton`, whose variants have no
/// solid-green fill (needed for "I know it").
class _VerdictButton extends StatefulWidget {
  /// Builds the button with its fixed label, icon, and colors.
  const _VerdictButton({
    required this.label,
    required this.icon,
    required this.background,
    required this.ink,
    required this.shadowColor,
    required this.onTap,
    this.borderColor,
  });

  /// The button's text.
  final String label;

  /// The button's icon.
  final IconData icon;

  /// The button's fill color.
  final Color background;

  /// The icon and text color.
  final Color ink;

  /// The button's drop-shadow color.
  final Color shadowColor;

  /// The button's border color, or null for no border.
  final Color? borderColor;

  /// Called when the button is tapped.
  final VoidCallback onTap;

  @override
  State<_VerdictButton> createState() => _VerdictButtonState();
}

/// Tracks whether [_VerdictButton] is currently held down, for its
/// press-down animation.
class _VerdictButtonState extends State<_VerdictButton> {
  /// Whether the button is currently held down.
  bool _pressed = false;

  /// Builds the pressable button, nudging it down slightly while held.
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, _pressed ? 2 : 0, 0),
        height: 54,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: widget.background,
          borderRadius: BorderRadius.circular(16),
          border: widget.borderColor != null ? Border.all(color: widget.borderColor!, width: 2) : null,
          boxShadow: [
            BoxShadow(color: widget.shadowColor, offset: Offset(0, _pressed ? 1 : 3)),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(widget.icon, size: 17, color: widget.ink),
            const SizedBox(width: 8),
            Text(
              widget.label,
              style: TextStyle(fontFamily: 'Nunito', fontSize: 15, fontWeight: FontWeight.w900, color: widget.ink),
            ),
          ],
        ),
      ),
    );
  }
}
