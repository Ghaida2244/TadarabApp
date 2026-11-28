import 'dart:async';

import 'package:flutter/material.dart';

import '../models/enums.dart';

/// Returns the fixed line shown under a [GenerationLoadingOverlay]'s
/// rotating messages, e.g. "Aiming for 10 questions · easy, medium".
/// [difficulties] always renders in the fixed easy/medium/hard order,
/// lowercase, regardless of the order the caller's own set iterates in.
/// [noun] is rendered exactly as the caller passes it, already
/// pluralized, since this helper has no way to pluralize an opaque
/// string itself.
String buildGenerationFixedLine({
  required int count,
  required String noun,
  required Set<DifficultyLevel> difficulties,
}) {
  // Put the selected difficulties in the fixed easy/medium/hard order.
  final orderedDifficulties = DifficultyLevel.values
      .where(difficulties.contains)
      .map((d) => d.name)
      .join(', ');
  return 'Aiming for $count $noun · $orderedDifficulties';
}

/// The wording one [GenerationLoadingOverlay] rotates through. Kept
/// separate from the overlay itself so a caller can reuse the overlay
/// with different wording without touching its own timer/fade logic.
class GenerationLoadingConfig {
  /// Builds the overlay's wording.
  const GenerationLoadingConfig({
    required this.sentence,
    required this.tip,
    required this.longWaitMessage,
  });

  /// The main rotating line, e.g. "Preparing your quiz...".
  final String sentence;

  /// The rotating line alternated with [sentence], e.g. a study tip.
  final String tip;

  /// Replaces the sentence/tip rotation once the long-wait threshold
  /// elapses, and stays; the rotation never resumes.
  final String longWaitMessage;
}

/// The full-screen overlay shown while a quiz or flashcard set is being
/// generated. Its sentence and tip alternate with a fade every
/// [rotationInterval]; after [longWaitThreshold] the rotation is
/// replaced by [GenerationLoadingConfig.longWaitMessage] for good, in
/// case generation is taking unusually long. [fixedLine] sits below the
/// rotating text and never changes. Returns a `Positioned.fill`, so it
/// must be placed inside a `Stack`.
class GenerationLoadingOverlay extends StatefulWidget {
  /// Builds the overlay.
  const GenerationLoadingOverlay({
    super.key,
    required this.config,
    required this.fixedLine,
    this.rotationInterval = const Duration(seconds: 5),
    this.longWaitThreshold = const Duration(seconds: 45),
  });

  /// The wording this overlay rotates through.
  final GenerationLoadingConfig config;

  /// The settings line shown below the rotating text; never changes.
  final String fixedLine;

  /// How often the sentence/tip rotation flips. Exposed so tests can drive
  /// it with a short, controlled duration instead of waiting on 45 real
  /// seconds of wall-clock time.
  final Duration rotationInterval;

  /// How long the rotation runs before being replaced by
  /// [GenerationLoadingConfig.longWaitMessage] for good. Exposed for the
  /// same testability reason as [rotationInterval].
  final Duration longWaitThreshold;

  @override
  State<GenerationLoadingOverlay> createState() =>
      _GenerationLoadingOverlayState();
}

/// Holds [GenerationLoadingOverlay]'s rotation and timer state.
class _GenerationLoadingOverlayState extends State<GenerationLoadingOverlay> {
  /// Whether the tip, rather than the sentence, is currently shown.
  bool _showingTip = false;

  /// Whether the long-wait message has replaced the rotation.
  bool _longWait = false;

  /// Flips the sentence/tip rotation on a schedule.
  Timer? _rotationTimer;

  /// Fires once, to switch to the long-wait message.
  Timer? _longWaitTimer;

  /// Counts every rotation, giving each message transition a unique key
  /// (a plain two-value toggle would reuse a key while its previous
  /// occurrence is still mid-fade-out).
  int _tick = 0;

  /// Starts the rotation timer and the long-wait timer.
  @override
  void initState() {
    super.initState();
    _rotationTimer = Timer.periodic(widget.rotationInterval, (_) {
      if (!mounted) return;
      setState(() {
        _showingTip = !_showingTip;
        _tick++;
      });
    });
    _longWaitTimer = Timer(widget.longWaitThreshold, () {
      if (!mounted) return;
      // Stop the rotation timer too, rather than let it keep ticking.
      _rotationTimer?.cancel();
      setState(() {
        _longWait = true;
        _tick++;
      });
    });
  }

  /// Cancels both timers so neither fires after the widget leaves the
  /// tree.
  @override
  void dispose() {
    _rotationTimer?.cancel();
    _longWaitTimer?.cancel();
    super.dispose();
  }

  /// Builds the spinner, the currently showing message, and the fixed
  /// line.
  @override
  Widget build(BuildContext context) {
    final message = _longWait
        ? widget.config.longWaitMessage
        : (_showingTip ? widget.config.tip : widget.config.sentence);

    return Positioned.fill(
      child: Container(
        color: const Color(0xE60B0F5B),
        padding: const EdgeInsets.all(34),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(
              width: 46,
              height: 46,
              child: CircularProgressIndicator(
                strokeWidth: 5,
                valueColor: AlwaysStoppedAnimation(Colors.white),
              ),
            ),
            const SizedBox(height: 18),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 400),
              child: Text(
                message,
                key: ValueKey(_tick),
                style: const TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 13),
            Text(
              widget.fixedLine,
              style: const TextStyle(
                fontFamily: 'Nunito',
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: Color(0xB3FFFFFF),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
