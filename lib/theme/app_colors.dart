import 'package:flutter/material.dart';

/// The app's color palette. Every screen should build on these tokens
/// rather than hardcoding hex values, so a future palette change
/// happens in one place.
class AppColors {
  /// Private; this class is never instantiated.
  AppColors._();

  // Brand colors.
  /// Primary navy: headline text, primary buttons, focused/filled field borders.
  static const Color navy = Color(0xFF0B0F5B);

  /// Darker navy used for the hard-offset shadow under navy buttons.
  static const Color navyShadow = Color(0xFF070A3E);

  /// Brand red: links, the Forgot Password primary action, error accents.
  static const Color red = Color(0xFFE31B23);

  /// Darker red used for the hard-offset shadow under red buttons.
  static const Color redShadow = Color(0xFFA8141B);

  // Neutrals.
  /// The default screen background: pure white.
  static const Color background = Color(0xFFFFFFFF);

  /// The default (unfocused, empty, non-error) field border.
  static const Color borderDefault = Color(0xFFE2E6F5);

  /// A lighter grey outline, close to but distinct from [borderDefault].
  static const Color borderLight = Color(0xFFDDE1F0);

  /// Placeholder text and inactive icon color inside fields.
  static const Color placeholder = Color(0xFF9AA0C4);

  /// Secondary body text: subtitles, helper text.
  static const Color textSecondary = Color(0xFF7A80A6);

  /// The fill of a loading button; also muted text and icons on a
  /// disabled or unselected control.
  static const Color disabledMuted = Color(0xFF5B618F);

  /// The shadow tint under a disabled or loading button.
  static const Color disabledShadow = Color(0xFF474C74);

  /// Background for disabled fields and skeleton-like surfaces.
  static const Color surfaceMuted = Color(0xFFF7F8FD);

  /// A very faint off-white, used for list rows on top of a white
  /// sheet, distinct from [surfaceMuted].
  static const Color surfaceFaint = Color(0xFFFAFBFF);

  /// Background for the neutral circular back-button chip.
  static const Color chipBackground = Color(0xFFF1F3FA);

  /// Faint text on a disabled or loading screen.
  static const Color textOnDisabled = Color(0xFFC9CEE8);

  // Success colors: a valid field, a strong password, a matched
  // confirm-password.
  static const Color success = Color(0xFF16A34A);
  static const Color successDark = Color(0xFF15803D);
  static const Color successBackground = Color(0xFFF4FCF7);
  static const Color successBackgroundStrong = Color(0xFFE6F7EC);

  // Error colors: an invalid field, wrong credentials, an email already
  // registered.
  static const Color error = Color(0xFFE31B23);
  static const Color errorBackground = Color(0xFFFFF7F7);
  static const Color errorBannerBackground = Color(0xFFFFE9EA);
  static const Color errorBannerBorder = Color(0xFFF6C4C7);
  static const Color errorBannerHeading = Color(0xFF8F0C13);
  static const Color errorBannerBody = Color(0xFFA8141B);
  static const Color errorText = Color(0xFFC31018);

  // Warning colors, e.g. the resend-link cooldown chip.
  static const Color warningBackground = Color(0xFFFFF3DC);
  static const Color warningText = Color(0xFF8A5A06);

  // Password strength bar colors. Weak reuses the error colors and
  // Strong reuses the success colors; Medium sits between them.
  static const Color strengthMedium = Color(0xFFE8A33D);
  static const Color strengthMediumText = Color(0xFFB5720A);
  static const Color strengthTrackEmpty = Color(0xFFEEF0FF);

  /// A near-white background color, distinct from the auth screens'
  /// pure white [background]. Not currently used by any screen.
  static const Color homeBackground = Color(0xFFF7F8FD);

  /// The dot inside the points badge shown on the Learning Guide.
  static const Color pointsBadgeDot = Color(0xFFF5A524);

  /// A light navy tint, used widely for card and tile backgrounds,
  /// borders, and fills across the app.
  static const Color cardTint = Color(0xFFEEF0FF);

  /// A disabled red action's own fill, e.g. Next or Generate before
  /// it's ready, used across several features. Stays visibly
  /// red-tinted rather than going grey, so a disabled button stays
  /// visible instead of looking like the loading state.
  static const Color disabledRedFill = Color(0xFFF3A8AC);
}

/// Parses a "#RRGGBB" or "#AARRGGBB" hex string, as stored on `Course`
/// and `CalendarEvent`, into a [Color]. Falls back to
/// [AppColors.navy] for a malformed value rather than throwing.
Color parseHexColor(String hex) {
  var value = hex.trim();
  // Strip the leading "#" and add a full-opacity alpha if none is given.
  if (value.startsWith('#')) value = value.substring(1);
  if (value.length == 6) value = 'FF$value';
  final parsed = int.tryParse(value, radix: 16);
  return parsed == null ? AppColors.navy : Color(parsed);
}
