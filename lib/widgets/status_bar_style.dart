import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The luminance above which a header color counts as "light" (dark
/// icons). Set below the perceptual midpoint of 0.5, so a medium color
/// like amber still reads as light enough for dark icons.
const kStatusBarLuminanceThreshold = 0.4;

/// Returns the status-bar style for a header painted [headerColor]: dark
/// icons on a light header, light icons on a dark one. Always makes the
/// status bar's own background transparent, so the header's color shows
/// through it directly.
SystemUiOverlayStyle statusBarStyleFor(Color headerColor) {
  final isLight = headerColor.computeLuminance() > kStatusBarLuminanceThreshold;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    // Android.
    statusBarIconBrightness: isLight ? Brightness.dark : Brightness.light,
    // iOS: Brightness.light means a light bar, so dark content on top of it.
    statusBarBrightness: isLight ? Brightness.light : Brightness.dark,
  );
}
