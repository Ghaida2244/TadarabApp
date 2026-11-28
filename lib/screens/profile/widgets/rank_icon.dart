import 'package:flutter/material.dart';

import '../../../utils/rank.dart';

/// Draws the rank glyph: the same five-pointed star for every tier.
class RankIcon extends StatelessWidget {
  /// Builds the glyph for [tier] at [size].
  const RankIcon({
    super.key,
    required this.tier,
    required this.color,
    required this.size,
    this.filled = true,
  });

  /// 1-based tier number, as carried by [Rank.tier].
  final int tier;

  /// Stroke color, and fill color when [filled].
  final Color color;

  /// Width and height to paint at; the glyph scales from its 24×24 box.
  final double size;

  /// Whether the glyph is solid. A rank the student has reached is
  /// filled; one they haven't is outlined only.
  final bool filled;

  /// Builds the fixed-size box the glyph paints into.
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RankIconPainter(tier: tier, color: color, filled: filled),
        // Lets a test target one icon, and keeps the glyph out of the
        // semantics tree — the rank name beside it is the real label.
        isComplex: false,
      ),
    );
  }
}

/// Paints one tier's glyph, scaled from its 24×24 coordinate space.
class _RankIconPainter extends CustomPainter {
  /// Builds the painter for [tier].
  const _RankIconPainter({
    required this.tier,
    required this.color,
    required this.filled,
  });

  /// 1-based tier number, passed through to [rankIconPath].
  final int tier;

  /// Stroke color, and fill color when [filled].
  final Color color;

  /// Whether to fill the glyph, not just stroke it.
  final bool filled;

  /// Scales to [size] and strokes (and, when [filled], fills) the glyph.
  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 24.0;
    canvas.save();
    canvas.scale(scale);

    final path = rankIconPath(tier);
    if (filled) {
      canvas.drawPath(path, Paint()..color = color..style = PaintingStyle.fill);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    canvas.restore();
  }

  /// Repaints when the tier, color, or fill state changes.
  @override
  bool shouldRepaint(_RankIconPainter oldDelegate) =>
      oldDelegate.tier != tier ||
      oldDelegate.color != color ||
      oldDelegate.filled != filled;
}

/// Returns the glyph for [tier] as a [Path] in a 24×24 coordinate space:
/// the same five-pointed star for every tier. Public so the icon can be
/// unit-tested without a canvas. [tier] is accepted but unused: every
/// tier gets the same star, and an out-of-range tier does not throw.
Path rankIconPath(int tier) {
  return Path()
    ..moveTo(12, 4)
    ..lineTo(14.3, 8.8)
    ..lineTo(19.5, 9.5)
    ..lineTo(15.7, 13.1)
    ..lineTo(16.6, 18.3)
    ..lineTo(12, 15.8)
    ..lineTo(7.4, 18.3)
    ..lineTo(8.3, 13.1)
    ..lineTo(4.5, 9.5)
    ..lineTo(9.7, 8.8)
    ..close();
}
