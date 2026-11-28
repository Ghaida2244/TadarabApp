import 'package:flutter/material.dart';

import '../../../models/enums.dart';
import '../../../theme/app_theme.dart';

/// A card marked "I know it".
const _kPipKnown = Color(0xFF7BE0A0);

/// A card marked "Need review": white at 75% alpha, so it reads as
/// translucent against the navy header rather than opaque grey.
const _kPipNeedsReview = Color(0xBFFFFFFF);

/// A card not yet reached: white at 22% alpha.
const _kPipUntouched = Color(0x38FFFFFF);

/// One pip per card, shown against the navy header on both the Flip
/// Deck and Review Pass: red for the current card, green for known,
/// translucent white for needs review, faint translucent white for
/// not yet reached.
class ProgressPips extends StatelessWidget {
  /// Builds the pip row.
  const ProgressPips({
    super.key,
    required this.total,
    required this.currentIndex,
    required this.statuses,
  });

  /// How many pips to show.
  final int total;

  /// Which pip is the current card.
  final int currentIndex;

  /// One entry per card, in deck order; null means not yet rated.
  final List<ReviewStatus?> statuses;

  /// Builds one pip per card.
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < total; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: Container(
              key: ValueKey('pip-$i'),
              height: 6,
              decoration: BoxDecoration(
                color: _colorFor(i),
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// Returns a pip's color for its card's current state.
  Color _colorFor(int index) {
    if (index == currentIndex) return AppColors.red;
    final status = index < statuses.length ? statuses[index] : null;
    if (status == ReviewStatus.knowIt) return _kPipKnown;
    if (status == ReviewStatus.needsReview) return _kPipNeedsReview;
    return _kPipUntouched;
  }
}
