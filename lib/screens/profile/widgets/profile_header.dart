import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../profile_styles.dart';

/// The navy header the Profile tab shows: a generic avatar glyph, the
/// student's name, and an edit chip in the top-right corner.
///
/// The avatar is a glyph only; `Student` has no photo field.
class ProfileAvatarHeader extends StatelessWidget {
  /// Builds the header showing [name].
  const ProfileAvatarHeader({
    super.key,
    required this.name,
    required this.onEdit,
  });

  /// The student's name. Empty while the document is still loading.
  final String name;

  /// Called when the edit chip is tapped.
  final VoidCallback onEdit;

  /// Builds the avatar glyph, the name, and the edit chip.
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
      child: SafeArea(
        bottom: false,
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            Column(
              children: [
                const SizedBox(height: 16),
                Container(
                  width: 74,
                  height: 74,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.person_outline,
                    size: 36,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  name,
                  textAlign: TextAlign.center,
                  style: ProfileText.profileName,
                ),
              ],
            ),
            Positioned(
              top: 16,
              right: 0,
              child: Semantics(
                button: true,
                label: 'Edit profile',
                child: GestureDetector(
                  onTap: onEdit,
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.edit_outlined,
                      size: 17,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The white card every Profile row and panel sits on: a thin tinted
/// ring plus a flat drop shadow directly beneath it.
class ProfileCard extends StatelessWidget {
  /// Builds the card around [child].
  const ProfileCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 20,
    this.color = Colors.white,
  });

  /// The card's content.
  final Widget child;

  /// The card's inner padding.
  final EdgeInsets padding;

  /// The card's corner radius.
  final double borderRadius;

  /// The card's fill color.
  final Color color;

  /// Builds the tinted-ring, drop-shadow container around [child].
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          const BoxShadow(color: AppColors.cardTint, spreadRadius: 2),
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.07),
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: child,
    );
  }
}
