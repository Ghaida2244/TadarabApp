import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/app_button.dart';

/// The "new student" onboarding prompt, shown instead of
/// [ContinueOrStartCard] when the student has zero courses: a banner, a
/// 3-step guide, and a button to create the first course. Tapping the
/// button opens Add Course; on success, `home_screen.dart` switches the
/// bottom nav to the Courses tab instead of returning here.
class NewStudentOnboardingCard extends StatelessWidget {
  /// Builds the card. [onCreateFirstCourse] is called when the button is
  /// tapped.
  const NewStudentOnboardingCard({
    super.key,
    required this.onCreateFirstCourse,
  });

  /// Called when "Create my first course" is tapped.
  final VoidCallback onCreateFirstCourse;

  /// Builds the navy banner, the 3-step guide, and the create-course
  /// button.
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 26),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: AppColors.navy,
            borderRadius: BorderRadius.circular(26),
            boxShadow: const [
              BoxShadow(color: AppColors.navyShadow, offset: Offset(0, 5)),
            ],
          ),
          child: Stack(
            children: [
              Positioned(
                right: -26,
                top: -26,
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    color: AppColors.red.withValues(alpha: 0.35),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      "Let's get you set up",
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 250),
                    child: const Text(
                      'Turn your lectures into quizzes.',
                      style: TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.02 * 27,
                        color: Colors.white,
                        height: 1.15,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 250),
                    // Regular weight (400), not AppTypography.subtitle's
                    // baked-in 700 — that weight is only correct on auth
                    // screens.
                    child: Text(
                      'Add a course, drop in your slides, and study from questions written on your own material.',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        height: 1.55,
                        color: Colors.white,
                      ).copyWith(color: Colors.white.withValues(alpha: 0.8)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _OnboardingStep(
          number: 1,
          title: 'Create a course',
          subtitle: 'Takes about ten seconds',
          active: true,
        ),
        const SizedBox(height: 10),
        _OnboardingStep(
          number: 2,
          title: 'Upload your material',
          subtitle: 'PPTX, DOCX or TXT',
          active: false,
        ),
        const SizedBox(height: 10),
        _OnboardingStep(
          number: 3,
          title: 'Start studying',
          subtitle: 'Quiz or flashcards, your call',
          active: false,
        ),
        const SizedBox(height: 16),
        AppButton(
          label: 'Create my first course',
          variant: AppButtonVariant.accent,
          height: 58,
          borderRadius: 18,
          onPressed: onCreateFirstCourse,
        ),
      ],
    );
  }
}

/// One numbered row in the 3-step guide ("Create a course", "Upload your
/// material", "Start studying"). [active] only ever marks the first step,
/// since the other two depend on flows this card doesn't trigger.
class _OnboardingStep extends StatelessWidget {
  /// Builds step [number].
  const _OnboardingStep({
    required this.number,
    required this.title,
    required this.subtitle,
    required this.active,
  });

  /// The step's position, shown inside its circle.
  final int number;

  /// The step's heading.
  final String title;

  /// The step's helper text.
  final String subtitle;

  /// Whether this step is the current one. An active step's circle is red
  /// and full opacity; an inactive step is dimmed to 60%.
  final bool active;

  /// Builds the numbered circle and the title/subtitle pair beside it.
  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: active ? 1 : 0.6,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: AppColors.navy.withValues(alpha: 0.08),
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active ? AppColors.red : AppColors.cardTint,
                shape: BoxShape.circle,
              ),
              child: Text(
                '$number',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: active ? Colors.white : AppColors.navy,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.fieldLabel.copyWith(fontSize: 16),
                  ),
                  Text(
                    subtitle,
                    style: AppTypography.subtitle.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
