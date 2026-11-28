import 'package:flutter/material.dart';

import 'app_colors.dart';

export 'app_colors.dart';
export 'app_spacing.dart';
export 'app_typography.dart';

/// Assembles the Tadarab design system into a [ThemeData]. Buttons and
/// text fields are custom widgets rather than themed Material ones,
/// since the design's hard-offset button shadows and bordered fields
/// don't map onto Material's defaults; everything still draws its
/// colors and type from `AppColors`/`AppTypography`.
class AppTheme {
  /// Private; this class is never instantiated.
  AppTheme._();

  /// The one bundled font family name.
  static const String fontFamily = 'Nunito';

  /// Returns the app's theme, seeded from [AppColors.navy], with
  /// [fontFamily] applied everywhere and the splash effect disabled.
  static ThemeData get themeData {
    final base = ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.navy,
        primary: AppColors.navy,
        error: AppColors.error,
      ),
      scaffoldBackgroundColor: AppColors.background,
      fontFamily: fontFamily,
      useMaterial3: true,
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(fontFamily: fontFamily),
      splashFactory: NoSplash.splashFactory,
    );
  }
}
