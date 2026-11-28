import 'package:flutter/widgets.dart';

/// Wraps [child], typically a whole screen's body, so tapping any empty
/// area of it dismisses the keyboard. Needed on a screen whose footer
/// button stays pinned over the keyboard, since nothing else on screen
/// moves to let the student dismiss it otherwise.
///
/// Uses `HitTestBehavior.opaque` so a tap on genuinely empty space still
/// reaches this widget's own tap handler, while a tap on a real control
/// underneath (a button, field, or date picker) is still won by that
/// control's own recognizer and never also fires this one.
class DismissKeyboardOnTap extends StatelessWidget {
  /// Wraps [child] with the tap-to-dismiss behavior.
  const DismissKeyboardOnTap({super.key, required this.child});

  /// The screen content this wraps.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => FocusScope.of(context).unfocus(),
      child: child,
    );
  }
}
