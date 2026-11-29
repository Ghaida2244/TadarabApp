// Copy and colors for the Learning Guide, rendered by
// learning_guide_screen.dart: a heading and two GuidePointsTiles
// (kGuidePointsTiles), then a rank-progress line and six GuideItem
// explainer cards (kGuideItems), in that order.

import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';

/// A "how to earn points" tile.
class GuidePointsTile {
  /// Builds the tile.
  const GuidePointsTile({
    required this.label,
    required this.points,
    required this.unit,
    required this.color,
    required this.tint,
    required this.icon,
  });

  /// "Quiz" / "Flashcards".
  final String label;

  /// "+4" / "+2".
  final String points;

  /// "per correct answer" / "per card marked Known".
  final String unit;

  /// The tile's icon and value color.
  final Color color;

  /// The tile's background tint.
  final Color tint;

  /// The tile's icon.
  final IconData icon;
}

/// An explainer card lower down the guide.
class GuideItem {
  /// Builds the card.
  const GuideItem({
    required this.heading,
    required this.body,
    required this.color,
    required this.tint,
    required this.icon,
    this.scope,
  });

  /// The card's heading, e.g. "Retake".
  final String heading;

  /// The card's explanatory paragraph.
  final String body;

  /// The card's icon and heading-adjacent color.
  final Color color;

  /// The card's background tint.
  final Color tint;

  /// The card's icon.
  final IconData icon;

  /// The chip beside the heading, e.g. "LEARNING MODE"; null when the item
  /// applies everywhere.
  final String? scope;
}

/// The eyebrow above the points tiles.
const kGuideEarnHeading = 'HOW TO EARN POINTS';

/// The two point values, matching `pointsPerCorrectAnswer` (4) and
/// `kPointsPerKnownFlashcard` (2). Icons match Course Detail's Study
/// Tools tiles, so a Quiz/Flashcards choice looks the same everywhere.
const kGuidePointsTiles = [
  GuidePointsTile(
    label: 'Quiz',
    points: '+4',
    unit: 'per correct answer',
    color: AppColors.red,
    tint: AppColors.errorBannerBackground,
    icon: Icons.menu_book,
  ),
  GuidePointsTile(
    label: 'Flashcards',
    points: '+2',
    unit: 'per card marked Known',
    color: AppColors.navy,
    tint: AppColors.cardTint,
    icon: Icons.style,
  ),
];

/// The "Rank Progress" card's heading.
const kGuideRankHeading = 'Rank Progress';

/// The "Rank Progress" card's line.
const kGuideRankBody =
    'Points move you through 10 ranks. Nothing else affects it.';

/// The six explainer cards, in display order.
const kGuideItems = [
  GuideItem(
    heading: 'Difficulty Levels',
    // Matches the generation service's own difficulty definitions,
    // shared as-is by quiz and flashcard generation. One level per line
    // (plain \n) so the three read as a short list, not a run-on sentence.
    body:
        'Before generating, you choose one or more difficulty levels.\n'
        'Easy: recall a fact, term, or worked example from your material.\n'
        'Medium: understand one idea and use it: explain it, compare it, '
        'or apply it.\n'
        'Hard: connect two or more ideas to reach the answer.\n'
        'The meanings are the same for quizzes and flashcards.',
    color: AppColors.success,
    tint: AppColors.successBackgroundStrong,
    icon: Icons.bar_chart,
  ),
  GuideItem(
    heading: 'Retake',
    // `QuizSessionService.retakeSession` creates a brand-new session
    // rather than overwriting the source, and each retake's own
    // completion increments `totalPoints` again.
    body:
        'Redoes the session with the same settings but new questions or '
        'cards. Your original session is kept, and each retake earns its '
        'own points.',
    color: Color(0xFF2563EB),
    tint: Color(0xFFE8F0FE),
    icon: Icons.refresh,
  ),
  GuideItem(
    heading: 'Practice Now',
    scope: 'LEARNING MODE',
    body:
        'Gathers every question you got wrong into one session. Solve them '
        'again at your own pace, with no points, and come back anytime.',
    color: AppColors.pointsBadgeDot,
    tint: AppColors.warningBackground,
    icon: Icons.play_arrow,
  ),
  GuideItem(
    heading: 'Review Mistakes',
    scope: 'EXAM MODE',
    body:
        'Look back at the questions you got wrong. This is view-only, and '
        'you can open it anytime.',
    color: Color(0xFF0891B2),
    tint: Color(0xFFE0F5FA),
    icon: Icons.visibility_outlined,
  ),
  GuideItem(
    heading: 'Review Now',
    scope: 'FLASHCARDS',
    body:
        'Goes through only the cards marked "Needs Review," with '
        'Next/Previous to move at your pace.',
    color: Color(0xFF7C3AED),
    tint: Color(0xFFF1EAFE),
    icon: Icons.collections_bookmark_outlined,
  ),
  GuideItem(
    heading: 'Streak',
    // `StreakService.recordStudyActivity` runs from both
    // `QuizSessionService` and `FlashcardSessionService`'s completion
    // paths, so either kind of session keeps the streak alive.
    body:
        'Finish one full session (quiz or flashcards) each day to keep your '
        'streak alive.',
    color: AppColors.red,
    tint: AppColors.errorBannerBackground,
    icon: Icons.local_fire_department,
  ),
];
