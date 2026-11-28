import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The visual state of an [AppTextField]. Callers compute this from
/// their own validation logic rather than the field inferring it,
/// since "filled" vs "empty" vs "invalid" means different things on
/// different screens.
enum AppFieldState {
  /// Untouched or empty: grey border, placeholder-colored text and icon.
  empty,

  /// Has content and isn't erroring: navy border, navy text and icon.
  filled,

  /// Passed a live check, e.g. Forgot Password's email format: green.
  success,

  /// Failed validation: red border and background, paired with
  /// `AppTextField.errorText`.
  error,
}

/// The bordered input box used on the Login, Create Account and Forgot
/// Password screens: a label above, an icon and text row, and either
/// helper or error text below.
class AppTextField extends StatelessWidget {
  /// Builds the field.
  const AppTextField({
    super.key,
    required this.label,
    required this.hintText,
    required this.controller,
    required this.leadingIcon,
    this.state = AppFieldState.empty,
    this.errorText,
    this.helperText,
    this.trailing,
    this.obscureText = false,
    this.keyboardType,
    this.enabled = true,
    this.focusNode,
    this.onChanged,
    this.borderColorOverride,
  });

  /// The text shown above the field.
  final String label;

  /// The placeholder text inside the field.
  final String hintText;

  /// Drives the field's text.
  final TextEditingController controller;

  /// The icon shown at the field's start.
  final IconData leadingIcon;

  /// Which of the four visual states to show.
  final AppFieldState state;

  /// Shown in red with a warning icon under the field; takes priority
  /// over [helperText].
  final String? errorText;

  /// Shown in grey under the field when there's no [errorText].
  final String? helperText;

  /// An extra widget at the field's end, e.g. the password show/hide
  /// toggle.
  final Widget? trailing;

  /// Whether to hide the typed text, for a password field.
  final bool obscureText;

  /// The keyboard type to show.
  final TextInputType? keyboardType;

  /// Whether the field accepts input.
  final bool enabled;

  /// Controls the field's focus.
  final FocusNode? focusNode;

  /// Called when the field's text changes.
  final ValueChanged<String>? onChanged;

  /// Overrides just the border color, leaving the background and icon
  /// color driven by [state] as usual. Used when a field needs a green
  /// border, e.g. because it live-matches another field, without the
  /// full [AppFieldState.success] look. Null leaves [state] in full
  /// control.
  final Color? borderColorOverride;

  /// Returns the field's border color for its current state, or the
  /// override if given.
  Color get _borderColor {
    if (borderColorOverride != null) return borderColorOverride!;
    if (!enabled) return AppColors.borderDefault;
    switch (state) {
      case AppFieldState.empty:
        return AppColors.borderDefault;
      case AppFieldState.filled:
        return AppColors.navy;
      case AppFieldState.success:
        return AppColors.success;
      case AppFieldState.error:
        return AppColors.error;
    }
  }

  /// Returns the field's fill color for its current state.
  Color get _backgroundColor {
    if (!enabled) return AppColors.surfaceMuted;
    switch (state) {
      case AppFieldState.success:
        return AppColors.successBackground;
      case AppFieldState.error:
        return AppColors.errorBackground;
      case AppFieldState.empty:
      case AppFieldState.filled:
        return Colors.white;
    }
  }

  /// Returns the leading icon's color for its current state.
  Color get _iconColor {
    if (!enabled) return AppColors.textSecondary;
    switch (state) {
      case AppFieldState.empty:
        return AppColors.placeholder;
      case AppFieldState.filled:
        return AppColors.navy;
      case AppFieldState.success:
        return AppColors.success;
      case AppFieldState.error:
        return AppColors.error;
    }
  }

  /// Builds the label, the bordered row, and the helper or error text
  /// below.
  @override
  Widget build(BuildContext context) {
    final bool showError = errorText != null && errorText!.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTypography.fieldLabel),
        const SizedBox(height: AppSpacing.xs),
        Container(
          height: AppDimens.fieldHeight,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          decoration: BoxDecoration(
            color: _backgroundColor,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: _borderColor, width: 2),
          ),
          child: Row(
            children: [
              Icon(leadingIcon, size: 18, color: _iconColor),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  enabled: enabled,
                  obscureText: obscureText,
                  keyboardType: keyboardType,
                  onChanged: onChanged,
                  style: obscureText
                      ? AppTypography.fieldPassword
                      : AppTypography.fieldInput,
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    hintText: hintText,
                    hintStyle: AppTypography.fieldInput.copyWith(
                      color: AppColors.placeholder,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: AppSpacing.sm),
                trailing!,
              ],
            ],
          ),
        ),
        if (showError || (helperText != null && helperText!.isNotEmpty)) ...[
          const SizedBox(height: AppSpacing.xs),
          if (showError)
            InlineFieldError(errorText!)
          else
            Text(helperText!, style: AppTypography.helper),
        ],
      ],
    );
  }
}

/// The red icon and text row used for a field's error message.
/// Extracted so a screen needing custom layout below a field, such as
/// Create Account's password strength bar between the field and its
/// error, can reuse the exact same row.
class InlineFieldError extends StatelessWidget {
  /// Builds the row showing [text].
  const InlineFieldError(this.text, {super.key});

  /// The error message to show.
  final String text;

  /// Builds the warning icon and error text row.
  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.error_outline, size: 15, color: AppColors.error),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            text,
            style: AppTypography.helper.copyWith(color: AppColors.errorText),
          ),
        ),
      ],
    );
  }
}
