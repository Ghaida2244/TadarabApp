import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/draggable_overflow_text.dart';

/// The "QUESTION" tag's background color.
const _kQuestionTagBg = Color(0xFFFFE9EA);

/// The "QUESTION" tag's text color.
const _kQuestionTagInk = Color(0xFFA8141B);

/// The "ANSWER" tag's background color.
const _kAnswerTagBg = Color(0xFFE6F7EC);

/// The "ANSWER" tag's text color.
const _kAnswerTagInk = Color(0xFF15803D);

/// The front face's border tint.
const _kFrontRing = Color(0xFFEEF0FF);

/// The back face's border tint.
const _kBackRing = Color(0xFFC8EED8);

/// The back face's source-location strip's fixed width. Kept narrower
/// than the card (roughly 74% of its inner content width) and
/// horizontally centered, rather than edge-to-edge.
const _kSourceStripWidth = 230.0;

/// The back face's source-location strip's fixed height. Both held
/// fixed so the strip never grows or shrinks with the length of
/// [FlashcardCard.sourceLocation]; its text is capped at one line with
/// an ellipsis instead.
const _kSourceStripHeight = 54.0;

/// The flip card shown on both the Flip Deck and Review Pass screens:
/// the front shows the question, tapping flips to the answer and
/// source location. Rating and navigation controls live outside this
/// widget.
class FlashcardCard extends StatelessWidget {
  /// Builds the card, showing the front or back face per [flipped].
  const FlashcardCard({
    super.key,
    required this.frontText,
    required this.backText,
    required this.sourceLocation,
    required this.flipped,
    required this.onTap,
  });

  /// The question text.
  final String frontText;

  /// The answer text.
  final String backText;

  /// Where in the material this card came from.
  final String sourceLocation;

  /// Whether the back face is showing.
  final bool flipped;

  /// Called when the card is tapped.
  final VoidCallback onTap;

  /// Builds whichever face is current, fading and scaling between them.
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        transitionBuilder: (child, animation) {
          return ScaleTransition(
            scale: animation,
            child: FadeTransition(opacity: animation, child: child),
          );
        },
        child: flipped
            ? _CardFace(
                key: const ValueKey('flashcard-back'),
                ringColor: _kBackRing,
                child: _back(),
              )
            : _CardFace(
                key: const ValueKey('flashcard-front'),
                ringColor: _kFrontRing,
                child: _front(),
              ),
      ),
    );
  }

  /// Builds the question face.
  Widget _front() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const _Tag(label: 'QUESTION', background: _kQuestionTagBg, ink: _kQuestionTagInk),
        const SizedBox(height: AppSpacing.lg),
        Text(
          frontText,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: 'Nunito',
            fontSize: 20,
            fontWeight: FontWeight.w800,
            height: 1.4,
            color: AppColors.navy,
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.replay_outlined, size: 15, color: AppColors.placeholder),
            const SizedBox(width: 7),
            Text('Tap to flip', style: AppTypography.helper.copyWith(color: AppColors.placeholder)),
          ],
        ),
      ],
    );
  }

  /// Builds the answer face, with its source-location strip.
  Widget _back() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const _Tag(label: 'ANSWER', background: _kAnswerTagBg, ink: _kAnswerTagInk),
        const SizedBox(height: AppSpacing.lg),
        Text(
          backText,
          textAlign: TextAlign.center,
          // Matches the question text's own style in _front().
          style: const TextStyle(
            fontFamily: 'Nunito',
            fontSize: 20,
            fontWeight: FontWeight.w800,
            height: 1.4,
            color: AppColors.navy,
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),
        Container(
          key: const ValueKey('source-strip'),
          width: _kSourceStripWidth,
          height: _kSourceStripHeight,
          padding: const EdgeInsets.symmetric(horizontal: 13),
          decoration: BoxDecoration(
            color: AppColors.navy,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.menu_book_outlined,
                size: 17,
                color: Colors.white,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'FIND IT IN YOUR MATERIAL',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.07 * 10,
                        color: Colors.white.withValues(alpha: 0.75),
                      ),
                    ),
                    const SizedBox(height: 2),
                    DraggableOverflowText(
                      text: sourceLocation,
                      style: const TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                      fadeColor: AppColors.navy,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A fixed-size face container shared by [FlashcardCard]'s front and
/// back, so the card never changes shape when it flips.
class _CardFace extends StatelessWidget {
  /// Builds the face showing [child], bordered in [ringColor].
  const _CardFace({super.key, required this.child, required this.ringColor});

  /// The face's content.
  final Widget child;

  /// The face's border tint.
  final Color ringColor;

  /// The fixed width and height both faces share.
  static const double _size = 352;

  /// Builds the fixed-size container, scrolling its content vertically
  /// if it overflows; short content still centers when there is
  /// nothing to scroll.
  @override
  Widget build(BuildContext context) {
    return Container(
      width: _size,
      height: _size,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: ringColor, width: 2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A0B0F5B), // navy @ ~10% alpha
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Center(child: child),
            ),
          );
        },
      ),
    );
  }
}

/// The small "QUESTION"/"ANSWER" label pill shown at the top of each face.
class _Tag extends StatelessWidget {
  /// Builds the pill showing [label].
  const _Tag({required this.label, required this.background, required this.ink});

  /// The pill's text.
  final String label;

  /// The pill's background color.
  final Color background;

  /// The pill's text color.
  final Color ink;

  /// Builds the label pill.
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Nunito',
          fontSize: 10,
          fontWeight: FontWeight.w900,
          color: ink,
          letterSpacing: 0.07 * 10,
        ),
      ),
    );
  }
}
