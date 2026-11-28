import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The four visual looks an [AppButton] can have: solid navy, solid
/// red, navy-outlined with its own shadow, and grey-outlined with no
/// shadow.
enum AppButtonVariant { primary, accent, outlinedBrand, outlinedNeutral }

/// The app's shared button: a hard-offset shadow that flattens on
/// press, plus a built-in loading state so every screen shows the same
/// "in flight" look instead of each reinventing one.
class AppButton extends StatefulWidget {
  /// Builds the button.
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.loading = false,
    this.loadingLabel,
    this.height,
    this.borderRadius,
    this.borderColor,
    this.shadowColor,
    this.disabledBackgroundColor,
    this.disabledRemovesShadow = false,
    this.fontSize,
    this.activeBorderColor,
    this.activeTextColor,
    this.activeShadowColor,
  });

  /// The button's text.
  final String label;

  /// Called when tapped while enabled. Null disables the button, for
  /// the loading state or a "submit disabled until valid" form.
  final VoidCallback? onPressed;

  /// Which of the four looks to use.
  final AppButtonVariant variant;

  /// Whether to show the spinner-and-label loading state.
  final bool loading;

  /// The label shown while [loading] is true, e.g. "Signing in…".
  /// Defaults to [label].
  final String? loadingLabel;

  /// Overrides the variant's default height. Button height is not fixed
  /// per variant across the app: the same accent variant is 56px on the
  /// auth screens but 52px or 58px on Home, so callers set the exact
  /// value they need.
  final double? height;

  /// Overrides the default corner radius.
  final double? borderRadius;

  /// Overrides the variant's default border color (outlined variants only).
  final Color? borderColor;

  /// Overrides the variant's default shadow color.
  final Color? shadowColor;

  /// The background used instead of the variant's normal one while
  /// disabled and not loading, e.g. a dimmed pink for a disabled red
  /// action, so a disabled button stays visible rather than looking
  /// like the generic loading state.
  final Color? disabledBackgroundColor;

  /// Drops the button's shadow entirely while disabled and not loading,
  /// paired with [disabledBackgroundColor].
  final bool disabledRemovesShadow;

  /// Overrides the variant's default label font size.
  final double? fontSize;

  /// Overrides an outlined variant's border color while enabled, so a
  /// secondary action can read as genuinely usable without needing its
  /// own variant.
  final Color? activeBorderColor;

  /// Overrides the label color while enabled, paired with
  /// [activeBorderColor].
  final Color? activeTextColor;

  /// Gives an outlined button the same hard-offset shadow a filled
  /// button has while enabled, paired with [activeBorderColor] and
  /// [activeTextColor]. Pass a soft tint, not a filled button's own
  /// shadow color, so it still reads as the lighter, secondary action.
  final Color? activeShadowColor;

  @override
  State<AppButton> createState() => _AppButtonState();
}

/// Holds [AppButton]'s pressed state and builds its content.
class _AppButtonState extends State<AppButton> {
  /// Whether the button is currently held down.
  bool _pressed = false;

  /// Whether the button responds to taps.
  bool get _enabled => widget.onPressed != null && !widget.loading;

  /// Resolves the button's height and colors from its variant and
  /// overrides, then builds the pressable, animated button shape.
  @override
  Widget build(BuildContext context) {
    final bool outlined =
        widget.variant == AppButtonVariant.outlinedBrand ||
        widget.variant == AppButtonVariant.outlinedNeutral;
    final double height =
        widget.height ??
        (outlined && widget.variant == AppButtonVariant.outlinedNeutral
            ? AppDimens.secondaryButtonHeight
            : AppDimens.buttonHeight);

    // Start from the variant's base colors, then layer on any overrides.
    var colors = _colorsFor(widget.variant, loading: widget.loading);
    if (widget.borderColor != null) {
      colors = colors.copyWithBorder(widget.borderColor);
    }
    if (widget.shadowColor != null) {
      colors = colors.copyWithShadow(widget.shadowColor);
    }
    // Apply the disabled-not-loading overrides.
    final bool disabledNotLoading = widget.onPressed == null && !widget.loading;
    if (disabledNotLoading && widget.disabledBackgroundColor != null) {
      colors = colors.copyWithBackground(widget.disabledBackgroundColor!);
    }

    if (disabledNotLoading && widget.disabledRemovesShadow) {
      colors = colors.copyWithShadow(null);
    }
    // Apply the enabled-not-loading overrides.
    final bool enabledNotLoading = widget.onPressed != null && !widget.loading;
    if (enabledNotLoading && widget.activeBorderColor != null) {
      colors = colors.copyWithBorder(widget.activeBorderColor);
    }
    if (enabledNotLoading && widget.activeTextColor != null) {
      colors = colors.copyWithText(widget.activeTextColor!);
    }
    if (enabledNotLoading && widget.activeShadowColor != null) {
      colors = colors.copyWithShadow(widget.activeShadowColor);
    }
    final double shadowOffset = colors.hasShadow ? (_pressed ? 1 : 3) : 0;

    return GestureDetector(
      onTapDown: _enabled ? (_) => setState(() => _pressed = true) : null,
      onTapUp: _enabled ? (_) => setState(() => _pressed = false) : null,
      onTapCancel: _enabled ? () => setState(() => _pressed = false) : null,
      onTap: _enabled ? widget.onPressed : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(
          0,
          colors.hasShadow && _pressed ? 4 : 0,
          0,
        ),
        width: double.infinity,
        height: height,
        decoration: BoxDecoration(
          color: colors.background,
          borderRadius: BorderRadius.circular(
            widget.borderRadius ?? AppRadius.lg,
          ),
          border: colors.border != null
              ? Border.all(color: colors.border!, width: 2)
              : null,
          boxShadow: colors.hasShadow
              ? [
                  BoxShadow(
                    color: colors.shadow!,
                    offset: Offset(0, shadowOffset),
                  ),
                ]
              : null,
        ),
        child: Center(child: _buildContent(colors)),
      ),
    );
  }

  /// Builds the spinner-and-label row while loading, or the plain
  /// label otherwise.
  Widget _buildContent(_ButtonColors colors) {
    if (widget.loading) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              valueColor: const AlwaysStoppedAnimation(Colors.white),
              backgroundColor: Colors.white.withValues(alpha: 0.35),
            ),
          ),
          const SizedBox(width: 11),
          Text(
            widget.loadingLabel ?? widget.label,
            style: AppTypography.button,
          ),
        ],
      );
    }
    final style =
        widget.variant == AppButtonVariant.outlinedBrand ||
            widget.variant == AppButtonVariant.outlinedNeutral
        ? AppTypography.buttonSecondary.copyWith(
            color: colors.text,
            fontSize: widget.fontSize,
          )
        : AppTypography.button.copyWith(
            color: colors.text,
            fontSize: widget.fontSize,
          );
    return Text(widget.label, style: style);
  }

  /// Returns the base colors for [variant], or the shared loading
  /// colors when [loading] is true.
  _ButtonColors _colorsFor(AppButtonVariant variant, {required bool loading}) {
    if (loading) {
      return _ButtonColors(
        background: AppColors.disabledMuted,
        shadow: AppColors.disabledShadow,
        text: Colors.white,
      );
    }
    switch (variant) {
      case AppButtonVariant.primary:
        return _ButtonColors(
          background: AppColors.navy,
          shadow: AppColors.navyShadow,
          text: Colors.white,
        );
      case AppButtonVariant.accent:
        return _ButtonColors(
          background: AppColors.red,
          shadow: AppColors.redShadow,
          text: Colors.white,
        );
      case AppButtonVariant.outlinedBrand:
        // Navy at roughly 50% alpha, not opaque, matching the mockup.
        return _ButtonColors(
          background: Colors.white,
          border: AppColors.navy,
          shadow: AppColors.navy.withValues(alpha: 0x80 / 0xFF),
          text: AppColors.navy,
        );
      case AppButtonVariant.outlinedNeutral:
        return _ButtonColors(
          background: Colors.white,
          border: AppColors.borderDefault,
          text: AppColors.textSecondary,
        );
    }
  }
}

/// One resolved set of colors for a button: its background, border,
/// shadow, and text color.
class _ButtonColors {
  /// Builds the colors.
  _ButtonColors({
    required this.background,
    this.border,
    this.shadow,
    required this.text,
  });

  /// The button's fill color.
  final Color background;

  /// The button's border color, if outlined.
  final Color? border;

  /// The button's shadow color, if it has one.
  final Color? shadow;

  /// The label's color.
  final Color text;

  /// Whether [shadow] is set.
  bool get hasShadow => shadow != null;

  /// Returns a copy with [border] replaced.
  _ButtonColors copyWithBorder(Color? border) => _ButtonColors(
    background: background,
    border: border,
    shadow: shadow,
    text: text,
  );

  /// Returns a copy with [shadow] replaced. Passing null removes the
  /// shadow.
  _ButtonColors copyWithShadow(Color? shadow) => _ButtonColors(
    background: background,
    border: border,
    shadow: shadow,
    text: text,
  );

  /// Returns a copy with [background] replaced.
  _ButtonColors copyWithBackground(Color background) => _ButtonColors(
    background: background,
    border: border,
    shadow: shadow,
    text: text,
  );

  /// Returns a copy with [text] replaced.
  _ButtonColors copyWithText(Color text) => _ButtonColors(
    background: background,
    border: border,
    shadow: shadow,
    text: text,
  );
}
