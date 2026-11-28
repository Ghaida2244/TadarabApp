import 'package:flutter/material.dart';

import '../../../logic/performance_tier.dart';
import '../../../logic/practice_shuffle.dart';
import '../../../models/enums.dart';
import '../../../services/flashcard_session_service.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_button.dart';
import '../flashcard_navigation.dart';
import 'flashcard_review_pass_screen.dart';

/// Shown after finishing a deck or a Retake. Reached either from
/// completing a deck (replacing the Flip Deck) or from "View performance
/// summary" on the Sessions list. When the deck was resumed from Home,
/// no Sessions screen is in the navigation stack, so this screen sits on
/// top of Home instead. Retake lives only on the Sessions list, not
/// duplicated here.
class FlashcardPerformanceSummaryScreen extends StatelessWidget {
  /// Builds the screen for the session's final tallies.
  const FlashcardPerformanceSummaryScreen({
    super.key,
    required this.uid,
    required this.courseId,
    required this.sessionId,
    required this.knownCount,
    required this.needsReviewCount,
    required this.earnedPoints,
    this.service,
  });

  /// The signed-in student's ID.
  final String uid;

  /// The session's course.
  final String courseId;

  /// The finished session.
  final String sessionId;

  /// The session's final known tally.
  final int knownCount;

  /// The session's final needs-review tally.
  final int needsReviewCount;

  /// Points earned for this session.
  final int earnedPoints;

  /// Overridable for tests; defaults to the real Firebase-backed service.
  final FlashcardSessionService? service;

  /// How many cards were reviewed in total.
  int get _total => knownCount + needsReviewCount;

  /// Returns the test double if given, otherwise a real service for this course.
  FlashcardSessionService _serviceFor(BuildContext context) =>
      service ?? FlashcardSessionService(uid: uid, courseId: courseId);

  /// Fetches the session's cards, keeps only the needs-review ones,
  /// shuffles them, and opens the Review Pass screen.
  Future<void> _reviewNow(BuildContext context) async {
    final flashcardService = _serviceFor(context);
    final flashcards = await flashcardService.fetchFlashcards(sessionId);
    final needsReview = flashcards
        .where((f) => f.reviewStatus == ReviewStatus.needsReview)
        .toList();
    if (!context.mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        // Shuffled fresh on every open, so a review pass does not
        // always show the same cards in the same order. The Review
        // Pass screen itself makes no writes; only the order given to
        // it differs.
        builder: (_) => FlashcardReviewPassScreen(
          flashcards: shuffleFlashcardsForReview(needsReview),
        ),
      ),
    );
  }

  /// Pops back to the Sessions list when it is in the navigation stack,
  /// otherwise to the first route (see `popToFlashcardSessions`).
  void _backToSessions(BuildContext context) {
    popToFlashcardSessions(context);
  }

  /// Builds the header, the known/needs-review stat cards, the tier
  /// message card, the points-earned strip, and the action buttons.
  @override
  Widget build(BuildContext context) {
    final tier = performanceTierFor(numerator: knownCount, denominator: _total);
    final tierInfo = _tierInfoFor(tier);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
            decoration: const BoxDecoration(
              color: AppColors.navy,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
            ),
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  const Text(
                    'Performance Summary',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.02 * 26,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '$_total CARDS REVIEWED',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.06 * 12,
                      color: Color(0x8CFFFFFF), // white @ 55% alpha
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 30, 22, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _StatCard(
                          icon: Icons.check_circle,
                          iconColor: AppColors.success,
                          iconBg: AppColors.successBackgroundStrong,
                          label: 'I know it',
                          value: '$knownCount',
                          valueColor: AppColors.success,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _StatCard(
                          icon: Icons.refresh,
                          iconColor: AppColors.red,
                          iconBg: AppColors.errorBannerBackground,
                          label: 'Need review',
                          value: '$needsReviewCount',
                          valueColor: AppColors.red,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: tierInfo.background,
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: [BoxShadow(color: tierInfo.shadow, offset: const Offset(0, 3))],
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                          child: Icon(tierInfo.icon, size: 24, color: tierInfo.ink),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            performanceTierMessage(tier),
                            style: TextStyle(
                              fontFamily: 'Nunito',
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              height: 1.5,
                              color: tierInfo.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                    decoration: BoxDecoration(
                      color: AppColors.warningBackground,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Points earned',
                          style: TextStyle(fontFamily: 'Nunito', fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.warningText),
                        ),
                        Text(
                          '+$earnedPoints',
                          style: const TextStyle(fontFamily: 'Nunito', fontSize: 24, fontWeight: FontWeight.w900, color: AppColors.warningText),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Kept outside the scrollable content above, so the buttons
          // stay anchored to the screen's actual bottom no matter how
          // short that content is. Only the bottom inset is handled
          // here, since the header above already covers the top one.
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 26),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (needsReviewCount >= 1) ...[
                    AppButton(
                      label: 'Review now',
                      height: 56,
                      shadowColor: AppColors.navyShadow.withValues(alpha: 0.6),
                      onPressed: () => _reviewNow(context),
                    ),
                    const SizedBox(height: 11),
                  ],
                  AppButton(
                    label: 'Back to sessions',
                    variant: AppButtonVariant.accent,
                    height: 56,
                    shadowColor: AppColors.redShadow.withValues(alpha: 0.6),
                    onPressed: () => _backToSessions(context),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One performance tier's icon and colors, for [_tierInfoFor].
class _TierInfo {
  /// Builds the tier's look.
  const _TierInfo({
    required this.icon,
    required this.background,
    required this.shadow,
    required this.ink,
  });

  /// The tier's icon.
  final IconData icon;

  /// The tier message card's background color.
  final Color background;

  /// The tier message card's drop-shadow color.
  final Color shadow;

  /// The icon and text color.
  final Color ink;
}

/// Returns [tier]'s icon and colors. The message text itself comes from
/// the shared `performanceTierMessage`, so it reads identically to
/// Quiz's own Performance Summary screen.
_TierInfo _tierInfoFor(PerformanceTier tier) {
  switch (tier) {
    case PerformanceTier.excellent:
      return const _TierInfo(
        icon: Icons.emoji_events,
        background: Color(0xFFE6F7EC),
        shadow: Color(0x3816A34A), // rgba(22,163,74,0.22)
        ink: Color(0xFF15803D),
      );
    case PerformanceTier.nice:
      return const _TierInfo(
        icon: Icons.star,
        background: AppColors.cardTint,
        shadow: Color(0x1F0B0F5B), // rgba(11,15,91,0.12)
        ink: AppColors.navy,
      );
    case PerformanceTier.needsWork:
      return const _TierInfo(
        icon: Icons.arrow_upward,
        background: AppColors.errorBannerBackground,
        shadow: Color(0x2EE31B23), // rgba(227,27,35,0.18)
        ink: Color(0xFFA8141B),
      );
  }
}

/// One stat tile on the summary screen (known count or needs-review count).
class _StatCard extends StatelessWidget {
  /// Builds the tile with its icon, label, and value.
  const _StatCard({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.label,
    required this.value,
    required this.valueColor,
  });

  /// The tile's icon.
  final IconData icon;

  /// The icon's color.
  final Color iconColor;

  /// The icon's circular background color.
  final Color iconBg;

  /// The tile's label text.
  final String label;

  /// The tile's number, already formatted as text.
  final String value;

  /// The number's text color.
  final Color valueColor;

  /// Builds the icon, the number, and the label.
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.cardTint, width: 2),
        boxShadow: [BoxShadow(color: AppColors.navy.withValues(alpha: 0.1), offset: const Offset(0, 3))],
      ),
      child: Column(
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
            child: Icon(icon, color: iconColor, size: 21),
          ),
          const SizedBox(height: 9),
          Text(value, style: TextStyle(fontFamily: 'Nunito', fontSize: 34, fontWeight: FontWeight.w900, height: 1, color: valueColor)),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(fontFamily: 'Nunito', fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 0.06 * 11, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
