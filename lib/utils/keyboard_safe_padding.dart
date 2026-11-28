import 'package:flutter/widgets.dart';

/// Returns [base] with the keyboard's current height added to its
/// bottom. Used on a scroll view above a footer button that must stay
/// pinned in place, so the keyboard does not permanently hide the form's
/// last field.
EdgeInsets keyboardSafePadding(BuildContext context, EdgeInsets base) {
  return base + EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom);
}
