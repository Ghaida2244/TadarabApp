import 'package:flutter/material.dart';

/// The translucent-white-on-color circular icon button used on
/// Flashcards' navy and red headers, for back and close buttons.
class HeaderCircleButton extends StatelessWidget {
  /// Builds the button.
  const HeaderCircleButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.size = 38,
    this.iconSize = 19,
  });

  /// The icon to show.
  final IconData icon;

  /// Called when the button is tapped.
  final VoidCallback onTap;

  /// The button's diameter.
  final double size;

  /// The icon's size.
  final double iconSize;

  /// Builds the translucent circular button.
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.2),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: iconSize, color: Colors.white),
      ),
    );
  }
}
