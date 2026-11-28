import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The circular back-arrow chip used to leave Create Account, Forgot
/// Password and Check Email. Dims when [enabled] is false, so it can't be
/// tapped away from mid-submit.
class BackButtonChip extends StatelessWidget {
  /// Builds the chip. [onTap] runs when tapped while [enabled].
  const BackButtonChip({super.key, required this.onTap, this.enabled = true});

  /// Called when the chip is tapped while enabled.
  final VoidCallback onTap;

  /// Whether the chip responds to taps; dims and ignores taps when false.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        width: AppDimens.backButtonSize,
        height: AppDimens.backButtonSize,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: AppColors.chipBackground,
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.arrow_back,
          size: 20,
          color: enabled ? AppColors.navy : AppColors.textOnDisabled,
        ),
      ),
    );
  }
}
