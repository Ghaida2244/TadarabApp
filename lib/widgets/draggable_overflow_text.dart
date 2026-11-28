import 'package:flutter/material.dart';

/// A `ScrollBehavior` that hides the scrollbar, so the drag-scroll area
/// looks like plain text.
class _NoScrollbarBehavior extends ScrollBehavior {
  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

/// Text that scrolls horizontally by a normal user drag when it's wider
/// than the space it's given, with no automatic movement. Fully static
/// when the text already fits, with no scroll view introduced at all.
/// Reuses `ScrollableTitlePill`'s own measurement technique rather than
/// that widget itself, since `ScrollableTitlePill` also imposes its own
/// pill container, which would change this widget's callers' existing
/// chip styling. Measures through a `GlobalKey`/`RenderBox` read after
/// layout rather than a `LayoutBuilder`, since this widget's callers sit
/// inside an unbounded-height `Column` where a `LayoutBuilder` throws
/// during a dry-layout pass.
class DraggableOverflowText extends StatefulWidget {
  /// Builds the text, fading into [fadeColor] at the trailing edge when
  /// it overflows.
  const DraggableOverflowText({
    super.key,
    required this.text,
    required this.style,
    required this.fadeColor,
  });

  /// The text to show.
  final String text;

  /// The text's style.
  final TextStyle style;

  /// The color the trailing-edge fade hint fades into; should match the
  /// caller's own background so the gradient reads as a soft edge.
  final Color fadeColor;

  @override
  State<DraggableOverflowText> createState() => _DraggableOverflowTextState();
}

/// Holds [DraggableOverflowText]'s measurement and scroll state.
class _DraggableOverflowTextState extends State<DraggableOverflowText> {
  /// Keys the invisible sizing box used to read the available width.
  final _measureKey = GlobalKey();

  /// Drives and observes the horizontal drag scroll.
  final _scrollController = ScrollController();

  /// The text's measured natural width.
  late double _textWidth;

  /// The width the parent actually offers, once known.
  double? _availableWidth;

  /// Whether the trailing-edge fade hint should currently show.
  bool _hasMoreToScroll = false;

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
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback(_checkAvailableWidth);
  }

  /// Re-measures the text whenever it or its style change, so a caller
  /// whose text resolves asynchronously after the first build does not
  /// keep using a stale measurement.
  @override
  void didUpdateWidget(covariant DraggableOverflowText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.text != oldWidget.text || widget.style != oldWidget.style) {
      _textWidth = _measure();
      WidgetsBinding.instance.addPostFrameCallback(_checkAvailableWidth);
    }
  }

  /// Reads the sizing box's actual width and updates whether there is
  /// more to scroll.
  void _checkAvailableWidth(Duration _) {
    if (!mounted) return;
    final box = _measureKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final width = box.size.width;
    if (_availableWidth == width) return;
    setState(() {
      _availableWidth = width;
      // True at the scroll position's start whenever the text overflows.
      _hasMoreToScroll = _textWidth > width;
    });
  }

  /// Updates whether there is more to scroll as the student drags.
  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    final hasMore = position.pixels < position.maxScrollExtent - 0.5;
    if (hasMore != _hasMoreToScroll) {
      setState(() => _hasMoreToScroll = hasMore);
    }
  }

  /// Whether the text is wider than the available space.
  bool get _needsScroll => _availableWidth != null && _textWidth > _availableWidth!;

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  /// Builds the plain text, or the scrollable version with its fade
  /// hint when it does not fit.
  @override
  Widget build(BuildContext context) {
    final text = Text(
      widget.text,
      style: widget.style,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.clip,
    );

    final needsScroll = _needsScroll;

    final content = needsScroll
        ? Stack(
            alignment: Alignment.centerRight,
            children: [
              ScrollConfiguration(
                behavior: _NoScrollbarBehavior(),
                child: SingleChildScrollView(
                  key: const ValueKey('draggable-overflow-scroll'),
                  controller: _scrollController,
                  scrollDirection: Axis.horizontal,
                  // Default (platform) physics — a normal finger drag,
                  // nothing custom.
                  child: text,
                ),
              ),
              if (_hasMoreToScroll)
                IgnorePointer(
                  key: const ValueKey('draggable-overflow-fade'),
                  child: Container(
                    width: 20,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          widget.fadeColor.withValues(alpha: 0),
                          widget.fadeColor,
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          )
        : text;

    return SizedBox(key: _measureKey, width: double.infinity, child: content);
  }
}
