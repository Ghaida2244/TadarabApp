import 'package:flutter/material.dart';

/// A full-bleed colored screen header: a title with an optional
/// subtitle, and a circular icon button. Shared by Add course, Add
/// Event, and every Profile sub-screen (Ranks, Edit Profile, the About
/// documents, the Learning Guide, and Study Reminder), so none of them
/// can drift apart.
///
/// Extends behind the status bar: its own [SafeArea] gives only the
/// header's content room below the status-bar inset, rather than the
/// caller wrapping its whole body in one and pushing the header's own
/// background down too.
class ScreenHeader extends StatelessWidget {
  /// Builds the header.
  const ScreenHeader({
    super.key,
    required this.title,
    this.subtitle,
    required this.backgroundColor,
    required this.onClose,
    this.icon = Icons.close,
    this.semanticLabel = 'Close',
    this.buttonOnStart = false,
  });

  /// The header's title text.
  final String title;

  /// Shown under [title] in a dimmer style, when given.
  final String? subtitle;

  /// The header's background color.
  final Color backgroundColor;

  /// Called when the circular button is tapped. Null disables the
  /// button and dims its icon, e.g. while a save started from this
  /// screen is in flight.
  final VoidCallback? onClose;

  /// The icon shown in the circular button. Defaults to a close "×"; a
  /// screen that is popped back to rather than closed passes
  /// [Icons.chevron_left] instead, paired with [semanticLabel].
  final IconData icon;

  /// The circular button's accessibility label. Defaults to 'Close',
  /// matching [icon]'s default; override together with [icon] so the
  /// two stay in sync.
  final String semanticLabel;

  /// Whether the circular button sits before the title (true) or after
  /// it (false, the default). Named "start"/"end" rather than
  /// "left"/"right" since the button is simply the header's `Row`'s
  /// first or last child, so [Directionality] places it correctly in an
  /// RTL layout without an explicit side check.
  final bool buttonOnStart;

  /// Builds the title column, the circular button, and places them in
  /// the header per [buttonOnStart].
  @override
  Widget build(BuildContext context) {
    final enabled = onClose != null;

    final titleColumn = Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // scaleDown only shrinks a title too big for its space, never
          // grows one that already fits, so a fitting title still renders
          // at its natural size. A title that doesn't fit shrinks as a
          // whole, single-line block instead of wrapping or truncating.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              title,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.02 * 26,
                color: Colors.white,
              ),
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Color(0xB3FFFFFF),
              ),
            ),
          ],
        ],
      ),
    );

    final button = Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        onTap: onClose,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: Color(0x29FFFFFF),
            shape: BoxShape.circle,
          ),
          child: Icon(
            icon,
            size: 18,
            color: Colors.white.withValues(alpha: enabled ? 1 : 0.4),
          ),
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: SafeArea(
        bottom: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: buttonOnStart
              ? [button, const SizedBox(width: 13), titleColumn]
              : [titleColumn, button],
        ),
      ),
    );
  }
}
