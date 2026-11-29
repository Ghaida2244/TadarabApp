import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The pill's horizontal padding.
const _kPillHPadding = 11.0;

/// The pill's vertical padding.
const _kPillVPadding = 6.0;

/// A pill that hugs [text] up to the full width its parent offers. If the
/// text is still too wide at that full width, the pill becomes exactly
/// that width and the text scrolls horizontally inside it by drag,
/// rather than wrapping to a second line or truncating with an ellipsis.
///
/// Reads the available width from an invisible, full-width sizing box
/// through a `GlobalKey` and `RenderBox` in a post-frame callback,
/// rather than a `LayoutBuilder`: a `LayoutBuilder` inside a parent that
/// needs `IntrinsicHeight` throws layout assertions and hangs
/// `pumpAndSettle` in tests. Reading a `RenderBox` after layout has
/// already finished avoids that: the first frame always renders the
/// plain, intrinsically-safe hugging layout, and only a later frame may
/// switch to the fixed-width scrolling one.
class ScrollableTitlePill extends StatefulWidget {
  /// Builds the pill showing [text] in [style].
  const ScrollableTitlePill({super.key, required this.text, required this.style});

  /// The text to show.
  final String text;

  /// The text's style.
  final TextStyle style;

  @override
  State<ScrollableTitlePill> createState() => _ScrollableTitlePillState();
}

/// Holds [ScrollableTitlePill]'s measured text width and the available
/// width once known.
class _ScrollableTitlePillState extends State<ScrollableTitlePill> {
  /// Keys the invisible sizing box used to read the available width.
  final _measureKey = GlobalKey();

  /// The text's measured natural width.
  late double _textWidth;

  /// The width the parent actually offers, once known.
  double? _availableWidth;

  /// Returns the text's natural width at its given style.
  double _measure() {
    final painter = TextPainter(
      text: TextSpan(text: widget.text, style: widget.style),
      textDirection: TextDirection.ltr,
    )..layout();
    return painter.width;
  }

  @override
  void initState() {
    super.initState();
    _textWidth = _measure();
    WidgetsBinding.instance.addPostFrameCallback(_checkAvailableWidth);
  }

  /// Re-measures the text whenever it or its style actually change, so a
  /// caller whose text resolves asynchronously after the first build
  /// still ends up with the real measured width, not a stale one.
  @override
  void didUpdateWidget(covariant ScrollableTitlePill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.text != oldWidget.text || widget.style != oldWidget.style) {
      _textWidth = _measure();
    }
  }

  /// Reads the sizing box's actual width and updates state if it changed.
  void _checkAvailableWidth(Duration _) {
    if (!mounted) return;
    final box = _measureKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    if (_availableWidth != box.size.width) {
      setState(() => _availableWidth = box.size.width);
    }
  }

  /// Builds the pill: hugging its content, or fixed-width and
  /// drag-scrollable if the text doesn't fit.
  @override
  Widget build(BuildContext context) {
    final contentWidth = _textWidth + _kPillHPadding * 2;
    final needsScroll =
        _availableWidth != null && contentWidth > _availableWidth!;

    final text = Text(
      widget.text,
      style: widget.style,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.clip,
    );

    final pill = Container(
      width: needsScroll ? _availableWidth : null,
      padding: const EdgeInsets.symmetric(
        horizontal: _kPillHPadding,
        vertical: _kPillVPadding,
      ),
      decoration: BoxDecoration(
        color: AppColors.cardTint,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: needsScroll
          ? SingleChildScrollView(scrollDirection: Axis.horizontal, child: text)
          : text,
    );

    // The measuring box spans the full width the parent offers, so a later
    // frame can learn the true available width; the visible pill inside
    // it still hugs its own content via Align.
    return SizedBox(
      key: _measureKey,
      width: double.infinity,
      child: Align(alignment: Alignment.centerLeft, child: pill),
    );
  }
}
