import 'package:flutter/material.dart';

/// The circular translucent-white icon button shown on Quiz navy
/// headers: back arrow (Sessions, Setup, Review Mistakes) or close/X
/// (Play's exit). White icon on a white-at-20%-alpha circle.
class QuizIconButton extends StatelessWidget {
  /// Builds the button showing [icon].
  const QuizIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.size = 38,
    this.semanticLabel,
  });

  /// The icon to show.
  final IconData icon;

  /// Called when the button is tapped.
  final VoidCallback onTap;

  /// The button's diameter; the icon scales to half of it.
  final double size;

  /// The button's accessibility label, or null for none.
  final String? semanticLabel;

  /// Builds the translucent circular button.
  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.2),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: size * 0.5, color: Colors.white),
        ),
      ),
    );
  }
}
