import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Wraps a single session card with up to two "peek" layers behind it
/// when its retake chain has more than one attempt, and makes the whole
/// thing tappable to open the group's focus view. Shared by the Quiz and
/// Flashcards Sessions lists and the Home Upcoming section for their
/// grouped-by-retake-chain cards; see `groupSessionsIntoStacks` in
/// `lib/logic/session_stacking.dart` for the grouping itself.
class SessionStackCard extends StatelessWidget {
  /// Builds the card, with peek layers behind it when [stackSize] is 2+.
  const SessionStackCard({
    super.key,
    required this.stackSize,
    required this.cardBuilder,
    this.onOpenStack,
  });

  /// Total attempts in this group. 1 renders [cardBuilder] alone, with
  /// no peek layers and no tap-to-open.
  final int stackSize;

  /// Builds the latest attempt's card. The caller decides whether to
  /// show its own action/delete buttons, hidden when [stackSize] is 2+.
  final WidgetBuilder cardBuilder;

  /// Opens the group's focus view. Only ever invoked when [stackSize]
  /// is 2+; a lone card ignores taps here entirely.
  final VoidCallback? onOpenStack;

  /// Whether this group has more than one attempt.
  bool get _stacked => stackSize > 1;

  /// How many peek layers to draw, capped at 2.
  int get _peeks => _stacked ? (stackSize - 1).clamp(0, 2) : 0;

  /// The nearest peek layer's fill color.
  static const _layer1Fill = AppColors.surfaceMuted;

  /// The farther peek layer's fill color.
  static const _layer2Fill = AppColors.cardTint;

  /// The peek layers' border color.
  static const _peekBorder = AppColors.borderDefault;

  @override
  Widget build(BuildContext context) {
    final peeks = _peeks;
    // Render a plain card when there is nothing to stack.
    if (peeks == 0) return cardBuilder(context);

    // Reserve extra space below the card per visible peek layer, animated
    // so the space changes smoothly if an attempt is later deleted.
    return AnimatedSize(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: Padding(
        padding: EdgeInsets.only(bottom: peeks * 8.0),
        child: Semantics(
          button: true,
          label: 'Session stack, $stackSize attempts',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onOpenStack,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                if (peeks >= 2)
                  _peekLayer(bottomOffset: 16, inset: 20, fill: _layer2Fill),
                if (peeks >= 1)
                  _peekLayer(bottomOffset: 8, inset: 10, fill: _layer1Fill),
                ExcludeSemantics(child: cardBuilder(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Builds one peek layer, positioned behind the top card. Each layer
  /// keeps its own drop shadow, a deliberate choice over a flat, no-shadow
  /// layer.
  Widget _peekLayer({
    required double bottomOffset,
    required double inset,
    required Color fill,
  }) {
    return Positioned(
      left: inset,
      right: inset,
      bottom: -bottomOffset,
      height: 44,
      child: ExcludeSemantics(
        child: Container(
          decoration: BoxDecoration(
            color: fill,
            border: Border.all(color: _peekBorder, width: 2),
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: AppColors.navy.withValues(alpha: 0.14),
                offset: const Offset(0, 4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
