import 'package:flutter/material.dart';

/// Wraps [child] with a dashed rounded-rectangle border. Flutter has no
/// built-in dashed border, so this draws one directly.
class DashedRoundedBorder extends StatelessWidget {
  /// Builds the border around [child].
  const DashedRoundedBorder({
    super.key,
    required this.child,
    required this.color,
    this.borderRadius = 12,
    this.strokeWidth = 2,
    this.dashWidth = 4,
    this.gapWidth = 3,
  });

  /// The content this border wraps.
  final Widget child;

  /// The dash color.
  final Color color;

  /// The corner radius.
  final double borderRadius;

  /// The line thickness.
  final double strokeWidth;

  /// The length of each dash.
  final double dashWidth;

  /// The gap between dashes.
  final double gapWidth;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedBorderPainter(
        color: color,
        radius: borderRadius,
        strokeWidth: strokeWidth,
        dashWidth: dashWidth,
        gapWidth: gapWidth,
      ),
      child: child,
    );
  }
}

/// Paints the dashed rounded-rectangle border for [DashedRoundedBorder].
class _DashedBorderPainter extends CustomPainter {
  /// Builds the painter from the border's own properties.
  _DashedBorderPainter({
    required this.color,
    required this.radius,
    required this.strokeWidth,
    required this.dashWidth,
    required this.gapWidth,
  });

  /// The dash color.
  final Color color;

  /// The corner radius.
  final double radius;

  /// The line thickness.
  final double strokeWidth;

  /// The length of each dash.
  final double dashWidth;

  /// The gap between dashes.
  final double gapWidth;

  @override
  void paint(Canvas canvas, Size size) {
    // Build the rounded-rectangle outline to draw dashes along.
    final rect = Rect.fromLTWH(
      strokeWidth / 2,
      strokeWidth / 2,
      size.width - strokeWidth,
      size.height - strokeWidth,
    );
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    final path = Path()..addRRect(rrect);

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    for (final metric in path.computeMetrics()) {
      // Tracks how far along this outline the drawing has reached.
      var distance = 0.0;
      // Alternates between drawing a dash and skipping a gap.
      var drawing = true;
      while (distance < metric.length) {
        final segment = drawing ? dashWidth : gapWidth;
        final end = (distance + segment).clamp(0.0, metric.length);
        if (drawing) {
          canvas.drawPath(metric.extractPath(distance, end), paint);
        }
        distance = end;
        drawing = !drawing;
      }
    }
  }

  /// Returns whether any border property changed since the last paint.
  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) {
    return color != oldDelegate.color ||
        radius != oldDelegate.radius ||
        strokeWidth != oldDelegate.strokeWidth ||
        dashWidth != oldDelegate.dashWidth ||
        gapWidth != oldDelegate.gapWidth;
  }
}
