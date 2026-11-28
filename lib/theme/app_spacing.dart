/// The app's gap and padding scale, smallest to largest.
class AppSpacing {
  /// Private; this class is never instantiated.
  AppSpacing._();

  static const double xs = 7;
  static const double sm = 10;
  static const double md = 14;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 26;
  static const double xxxl = 40;
}

/// Corner radii used across cards, buttons and fields.
class AppRadius {
  /// Private; this class is never instantiated.
  AppRadius._();

  /// Buttons, cards, the error/confirmation banners.
  static const double lg = 16;

  /// Text fields.
  static const double md = 14;

  /// Fully round shapes: avatars, the circular back-button chip, pill
  /// badges.
  static const double pill = 999;
}

/// Fixed control heights used across the app.
class AppDimens {
  /// Private; this class is never instantiated.
  AppDimens._();

  /// Standard text field height.
  static const double fieldHeight = 54;

  /// Primary/accent button height.
  static const double buttonHeight = 56;

  /// Secondary (outlined) button height.
  static const double secondaryButtonHeight = 52;

  /// The circular back-button chip's size.
  static const double backButtonSize = 40;
}
