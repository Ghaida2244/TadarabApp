import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The dimmed, full-screen "focus view" listing every attempt in one
/// session-stack group, latest first, each as a full card with its own
/// actions. Opened by tapping a collapsed `SessionStackCard`; Quiz and
/// Flashcards both use this, supplying [itemBuilder] for each attempt's
/// own full card.
///
/// Returns a `Positioned.fill`, so it must be placed as a conditional
/// child inside the caller's own `Stack`, rather than pushed as a route
/// or shown through an `OverlayEntry`. The caller is responsible for
/// intercepting the system back gesture to call [onClose] instead of
/// leaving the screen while this is open.
class SessionStackFocusView extends StatefulWidget {
  /// Builds the focus view.
  const SessionStackFocusView({
    super.key,
    required this.title,
    required this.subtitle,
    required this.itemCount,
    required this.itemBuilder,
    required this.onClose,
    this.reducedMotion = false,
  });

  /// The header's title, e.g. "3 attempts · Completed".
  final String title;

  /// The group's materials, shown under [title], ellipsized.
  final String subtitle;

  /// How many attempts to list.
  final int itemCount;

  /// Builds attempt [index]'s full card, already latest-first, same
  /// order as the collapsed stack's own peek layers.
  final IndexedWidgetBuilder itemBuilder;

  /// Called once the closing animation finishes.
  final VoidCallback onClose;

  /// Mirrors `MediaQuery.disableAnimations`. Passed in by the caller
  /// rather than read here, so this widget needs no `MediaQuery` lookup
  /// of its own to fake in a widget test.
  final bool reducedMotion;

  @override
  State<SessionStackFocusView> createState() => _SessionStackFocusViewState();
}

/// Holds [SessionStackFocusView]'s entrance/close animation state.
class _SessionStackFocusViewState extends State<SessionStackFocusView>
    with TickerProviderStateMixin {
  /// The delay between each staggered card's entrance.
  static const _staggerMs = 30;

  /// How long each card's own entrance animation runs.
  static const _itemDurationMs = 260;

  /// The most cards that get a staggered entrance.
  static const _maxStaggeredItems = 4;

  /// The entrance/close duration used under reduced motion.
  static const _reducedDurationMs = 150;

  /// Drives the cards' staggered entrance.
  late final AnimationController _entranceController;

  /// Drives the closing fade-out. Kept separate from [_entranceController]
  /// since that one's duration varies with the staggered item count, while
  /// closing always runs over a flat duration.
  late final AnimationController _closeController;

  /// Whether the dimmed backdrop is currently faded in.
  bool _scrimVisible = false;

  /// The total entrance duration, accounting for the stagger.
  int get _entranceDurationMs {
    if (widget.reducedMotion) return _reducedDurationMs;
    final staggeredItems = widget.itemCount.clamp(0, _maxStaggeredItems);
    final staggerSteps = staggeredItems == 0 ? 0 : staggeredItems - 1;
    return _itemDurationMs + staggerSteps * _staggerMs;
  }

  /// Starts the entrance animation and schedules the scrim's fade-in.
  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: _entranceDurationMs),
    )..forward();
    _closeController = AnimationController(
      vsync: this,
      duration: Duration(
        milliseconds: widget.reducedMotion ? _reducedDurationMs : 200,
      ),
    );
    // Fade the scrim in on its own flag, not tied to the entrance
    // controller, so it doesn't visually lag behind on a stack with many
    // staggered attempts.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _scrimVisible = true);
    });
  }

  /// Disposes both animation controllers.
  @override
  void dispose() {
    _entranceController.dispose();
    _closeController.dispose();
    super.dispose();
  }

  /// Fades the scrim out, plays the closing animation, then calls
  /// [SessionStackFocusView.onClose].
  Future<void> _requestClose() async {
    setState(() => _scrimVisible = false);
    await _closeController.forward(from: 0);
    if (!mounted) return;
    widget.onClose();
  }

  /// Returns the entrance animation for one card, staggered by [index].
  Animation<double> _itemAnimation(int index) {
    if (widget.reducedMotion) return _entranceController;
    final totalMs = _entranceController.duration!.inMilliseconds;
    final delayMs = index.clamp(0, _maxStaggeredItems - 1) * _staggerMs;
    final startFraction = (delayMs / totalMs).clamp(0.0, 1.0);
    final endFraction = ((delayMs + _itemDurationMs) / totalMs).clamp(
      0.0,
      1.0,
    );
    return CurvedAnimation(
      parent: _entranceController,
      curve: Interval(
        startFraction,
        endFraction < startFraction ? startFraction : endFraction,
        curve: Curves.easeOutCubic,
      ),
    );
  }

  /// Builds the dimmed backdrop, the tap-to-close layer, the header, and
  /// the animated list of attempt cards.
  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: AnimatedBuilder(
        animation: _closeController,
        builder: (context, child) {
          return Opacity(opacity: 1 - _closeController.value, child: child);
        },
        // One tap target spans the whole overlay. A tap caught by a more
        // specific descendant first (the close button, or a card's own
        // buttons) never reaches this; a plain tap on the header or a
        // card's background falls through and closes the view.
        child: GestureDetector(
          onTap: _requestClose,
          behavior: HitTestBehavior.opaque,
          child: Stack(
            children: [
              AnimatedOpacity(
                opacity: _scrimVisible ? 1 : 0,
                duration: Duration(
                  milliseconds: widget.reducedMotion ? 150 : 240,
                ),
                curve: Curves.easeOut,
                // Dim the screen behind with navy at 55% opacity.
                child: Container(color: AppColors.navy.withValues(alpha: 0.55)),
              ),
              Column(
                children: [
                  _FocusHeader(
                    title: widget.title,
                    subtitle: widget.subtitle,
                    onClose: _requestClose,
                  ),
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
                      itemCount: widget.itemCount,
                      separatorBuilder: (_, _) => const SizedBox(height: 14),
                      itemBuilder: (context, index) {
                        final animation = _itemAnimation(index);
                        return AnimatedBuilder(
                          animation: animation,
                          builder: (context, child) {
                            final content = Opacity(
                              opacity: animation.value,
                              child: child,
                            );
                            if (widget.reducedMotion) return content;
                            return Transform.translate(
                              offset: Offset(0, 18 * (1 - animation.value)),
                              child: content,
                            );
                          },
                          child: widget.itemBuilder(context, index),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The navy header shown at the top of [SessionStackFocusView].
class _FocusHeader extends StatelessWidget {
  /// Builds the header.
  const _FocusHeader({
    required this.title,
    required this.subtitle,
    required this.onClose,
  });

  /// The header's title text.
  final String title;

  /// The header's subtitle text.
  final String subtitle;

  /// Called when the close button is tapped.
  final VoidCallback onClose;

  /// Builds the header's title, subtitle, and close button.
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
      decoration: const BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: SafeArea(
        bottom: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Color(0xBFFFFFFF), // white @ 75% alpha
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            GestureDetector(
              onTap: onClose,
              child: Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.close, size: 18, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
