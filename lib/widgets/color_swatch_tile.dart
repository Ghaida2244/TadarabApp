import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The selected-state border's thickness, shared by [ColorSwatchTile]
/// and [CustomColorSwatchTile] so the two stay identical.
const double _kSelectedBorderWidth = 1.8;

/// The selected-state border's opacity.
const double _kSelectedBorderOpacity = 0.75;

/// One rounded-square color option in a color-picking grid, used by
/// both Add Course's preset swatches and Add Event's default/recent/
/// selected tiles, so the two screens' grids look and behave
/// identically. Shows a check when [selected], or, while [locked], a
/// dimmed tile with an "×" instead, since a color already claimed
/// elsewhere can't be picked.
class ColorSwatchTile extends StatelessWidget {
  /// Builds the tile.
  const ColorSwatchTile({
    super.key,
    required this.color,
    required this.hex,
    required this.selected,
    this.locked = false,
    required this.onTap,
    this.onRemove,
  });

  /// The swatch's fill.
  final Color color;

  /// The same color as a "#RRGGBB" string, for its accessibility
  /// label. Kept separate from [color] rather than derived from it,
  /// since converting a [Color] back to hex is handled by
  /// `hexFromColor` in the Calendar's own color helpers, not here.
  final String hex;

  /// Whether this tile is the currently picked color.
  final bool selected;

  /// Whether this color is already claimed and can't be picked.
  final bool locked;

  /// Called when the tile is tapped.
  final VoidCallback onTap;

  /// Called when the remove badge is tapped. Draws a small
  /// always-visible "×" badge with its own larger tap area when given;
  /// null hides the badge entirely.
  final VoidCallback? onRemove;

  /// Builds the swatch, dimmed with an "×" when locked, checked when
  /// selected, with the optional remove badge on top.
  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Color $hex',
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          GestureDetector(
            onTap: locked ? null : onTap,
            child: Opacity(
              opacity: locked ? 0.3 : 1,
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: selected
                        ? AppColors.navy.withValues(alpha: _kSelectedBorderOpacity)
                        : Colors.transparent,
                    width: _kSelectedBorderWidth,
                  ),
                  boxShadow: locked
                      ? null
                      : [
                          BoxShadow(
                            color: AppColors.navy.withValues(alpha: 0.15),
                            offset: const Offset(0, 4),
                          ),
                        ],
                ),
                child: Icon(
                  selected
                      ? Icons.check
                      : locked
                      ? Icons.close
                      : null,
                  size: 18,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          if (onRemove != null) _RemoveBadge(hex: hex, onRemove: onRemove!),
        ],
      ),
    );
  }
}

/// The small "×" a removable [ColorSwatchTile] shows at its top-right
/// corner, with a tap area larger than its drawn circle so it is easy
/// to hit without stealing taps from the rest of the tile.
class _RemoveBadge extends StatelessWidget {
  /// Builds the badge for a tile showing [hex].
  const _RemoveBadge({required this.hex, required this.onRemove});

  /// The color this badge removes, for its accessibility label.
  final String hex;

  /// Called when the badge is tapped.
  final VoidCallback onRemove;

  /// Builds the badge with its enlarged invisible tap area.
  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: -6,
      right: -6,
      child: Semantics(
        button: true,
        label: 'Remove color $hex',
        child: GestureDetector(
          onTap: onRemove,
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            color: Colors.transparent,
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: AppColors.navy.withValues(alpha: 0.55),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.5),
              ),
              child: const Icon(Icons.close, size: 10, color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

/// The rainbow-gradient "+" tile that opens a full color picker, in the
/// same grid as [ColorSwatchTile].
class CustomColorSwatchTile extends StatelessWidget {
  /// Builds the tile.
  const CustomColorSwatchTile({
    super.key,
    required this.selected,
    required this.onTap,
  });

  /// Whether the "+" tile is shown as the picked one. Add Course sets
  /// it when the picked color came from the picker; Add Event always
  /// passes false and adds an extra tile for the picked color instead.
  final bool selected;

  /// Called when the tile is tapped.
  final VoidCallback onTap;

  /// Builds the rainbow-gradient tile.
  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Custom color',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected
                  ? AppColors.navy.withValues(alpha: _kSelectedBorderOpacity)
                  : Colors.transparent,
              width: _kSelectedBorderWidth,
            ),
            gradient: const SweepGradient(
              colors: [
                Color(0xFFFF0000),
                Color(0xFFFFD400),
                Color(0xFF38D200),
                Color(0xFF00D4C8),
                Color(0xFF0066FF),
                Color(0xFF8A00E6),
                Color(0xFFFF00A8),
                Color(0xFFFF0000),
              ],
            ),
          ),
          child: Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.92),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.add, size: 16, color: AppColors.navy),
          ),
        ),
      ),
    );
  }
}
