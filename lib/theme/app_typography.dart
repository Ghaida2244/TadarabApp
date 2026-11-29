import 'package:flutter/material.dart';

import 'app_colors.dart';

/// The app's text styles, built on the bundled Nunito font. Named by
/// role rather than size, so screens describe intent, e.g. `fieldLabel`,
/// not pixels.
class AppTypography {
  /// Private; this class is never instantiated.
  AppTypography._();

  /// Returns a `TextStyle` on the Nunito font family, at [size] and
  /// [weight], with [AppColors.navy] as the default color.
  static TextStyle _nunito(
    double size,
    FontWeight weight, {
    Color? color,
    double? letterSpacing,
    double? height,
  }) {
    return TextStyle(
      fontFamily: 'Nunito',
      fontSize: size,
      fontWeight: weight,
      color: color ?? AppColors.navy,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  /// A large promo headline. Not currently used by any screen.
  static TextStyle get display =>
      _nunito(38, FontWeight.w900, letterSpacing: -0.02 * 38, height: 1.1);

  /// Screen titles, e.g. "Create Account", "Forgot Password".
  static TextStyle get screenTitle =>
      _nunito(28, FontWeight.w900, letterSpacing: -0.02 * 28);

  /// A slightly smaller screen title variant, e.g. Login, Check your email.
  static TextStyle get screenTitleCompact =>
      _nunito(26, FontWeight.w900, letterSpacing: -0.02 * 26);

  /// The Welcome screen's tagline.
  static TextStyle get promoTitle =>
      _nunito(24, FontWeight.w900, letterSpacing: -0.01 * 24);

  /// A primary button's label.
  static TextStyle get button =>
      _nunito(16, FontWeight.w900, color: Colors.white);

  /// A secondary, outlined button's label.
  static TextStyle get buttonSecondary => _nunito(15, FontWeight.w900);

  /// Field input text and placeholder text.
  static TextStyle get fieldInput =>
      _nunito(15, FontWeight.w700, color: AppColors.navy);

  /// Filled password dots.
  static TextStyle get fieldPassword => _nunito(
    17,
    FontWeight.w900,
    color: AppColors.navy,
    letterSpacing: 0.18 * 17,
  );

  /// Subtitle and supporting body text under a screen title.
  static TextStyle get subtitle =>
      _nunito(14, FontWeight.w700, color: AppColors.textSecondary, height: 1.5);

  /// Field labels, e.g. "Email", "Password".
  static TextStyle get fieldLabel => _nunito(12, FontWeight.w900);

  /// Inline helper or error text under a field.
  static TextStyle get helper =>
      _nunito(12, FontWeight.w800, color: AppColors.textSecondary);

  /// Small links and footer text, e.g. "Create an account".
  static TextStyle get link =>
      _nunito(13, FontWeight.w900, color: AppColors.red);

  /// Small body text paired with [link].
  static TextStyle get footerBody =>
      _nunito(13, FontWeight.w800, color: AppColors.textSecondary);

  /// The password-strength bar's label: "Weak", "Medium", or "Strong".
  static TextStyle get strengthLabel => _nunito(11, FontWeight.w900);

  /// An error or warning banner's heading.
  static TextStyle get bannerHeading =>
      _nunito(14, FontWeight.w900, color: AppColors.errorBannerHeading);

  /// An error or warning banner's body text.
  static TextStyle get bannerBody => _nunito(
    12,
    FontWeight.w800,
    color: AppColors.errorBannerBody,
    height: 1.5,
  );

  /// A small eyebrow label. Not currently used by any screen.
  static TextStyle get eyebrow => _nunito(
    13,
    FontWeight.w900,
    color: AppColors.red,
    letterSpacing: 0.08 * 13,
  );

  // Styles named for the Quiz feature, also reused by Flashcards and
  // the shared leave-session sheet.

  /// A navy-header screen title, white on the navy header bar.
  static TextStyle get quizHeaderTitle => _nunito(
    24,
    FontWeight.w900,
    color: Colors.white,
    letterSpacing: -0.02 * 24,
  );

  /// Small meta text on a navy header, e.g. a session count.
  static TextStyle get quizHeaderMeta => _nunito(
    13,
    FontWeight.w900,
    color: Colors.white.withValues(alpha: 0.65),
  );

  /// Section eyebrow labels, e.g. "MATERIALS", "DIFFICULTY", "IN PROGRESS".
  static TextStyle get quizEyebrow => _nunito(
    12,
    FontWeight.w900,
    color: AppColors.placeholder,
    letterSpacing: 0.06 * 12,
  );

  /// A session or material card's title line.
  static TextStyle get quizCardTitle =>
      _nunito(17, FontWeight.w900, height: 1.25);

  /// A pill or badge label, e.g. "LEARNING" or "EXAM".
  static TextStyle get quizBadge =>
      _nunito(10, FontWeight.w900, letterSpacing: 0.04 * 10);

  /// A status label paired with a colored dot, e.g. "Completed".
  static TextStyle get quizStatus => _nunito(12, FontWeight.w900);

  /// The quiz question text itself.
  static TextStyle get quizQuestion =>
      _nunito(21, FontWeight.w900, height: 1.35);

  /// An answer option's text. [weight] varies between the selected and
  /// revealed states, so the caller passes it explicitly.
  static TextStyle quizOption(FontWeight weight, {Color? color}) =>
      _nunito(15, weight, color: color ?? AppColors.navy, height: 1.4);

  /// An option's lettered key circle, e.g. A, B, C, D.
  static TextStyle get quizOptionKey => _nunito(12, FontWeight.w900);

  /// A panel's small uppercase label, e.g. "EXPLANATION".
  static TextStyle quizPanelLabel({Color? color}) => _nunito(
    11,
    FontWeight.w900,
    color: color ?? AppColors.placeholder,
    letterSpacing: 0.06 * 11,
  );

  /// An explanation panel's body text.
  static TextStyle get quizPanelBody =>
      _nunito(14, FontWeight.w800, height: 1.6);

  /// The source-location strip's value text, e.g. "Lecture 1 · Slide 8".
  static TextStyle get quizSourceValue =>
      _nunito(14, FontWeight.w900, color: Colors.white);

  /// Performance Summary's screen title.
  static TextStyle get quizSummaryTitle => _nunito(
    26,
    FontWeight.w900,
    color: Colors.white,
    letterSpacing: -0.02 * 26,
    height: 1.15,
  );

  /// The big correct/wrong count numbers.
  static TextStyle quizResultCount(Color color) =>
      _nunito(34, FontWeight.w900, color: color, height: 1);

  /// "CORRECT"/"WRONG" labels shown under the counts.
  static TextStyle get quizResultCountLabel => _nunito(
    11,
    FontWeight.w900,
    color: AppColors.textSecondary,
    letterSpacing: 0.06 * 11,
  );

  /// The motivational result line.
  static TextStyle quizResultLine(Color color) =>
      _nunito(14, FontWeight.w900, color: color, height: 1.5);

  /// The points strip's label and value, in the summary screen.
  static TextStyle get quizPointsLabel =>
      _nunito(14, FontWeight.w900, color: AppColors.warningText);
  static TextStyle get quizPointsValue =>
      _nunito(24, FontWeight.w900, color: AppColors.warningText);

  /// A dialog's title and body copy, e.g. a limit, delete, or exit
  /// confirmation.
  static TextStyle get quizDialogTitle => _nunito(19, FontWeight.w900);
  static TextStyle get quizDialogBody => _nunito(
    14,
    FontWeight.w700,
    color: AppColors.textSecondary,
    height: 1.6,
  );

  /// The empty-state title and body, e.g. on the Sessions screens.
  static TextStyle get quizEmptyTitle => _nunito(20, FontWeight.w900);
  static TextStyle get quizEmptyBody => _nunito(
    13,
    FontWeight.w700,
    color: AppColors.textSecondary,
    height: 1.55,
  );
}
