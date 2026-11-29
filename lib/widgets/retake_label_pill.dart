import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The "ORIGINAL" / "RETAKE N" pill shown on a session card, shared by
/// Quiz and Flashcards so the two render it identically.
class RetakeLabelPill extends StatelessWidget {
  /// Builds the pill showing [label], uppercased.
  const RetakeLabelPill(this.label, {super.key});

  /// The label text to show, e.g. "Original" or "Retake 2". Comes from
  /// `sessionCardRetakeLabel` in `lib/models/session.dart`.
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label.toUpperCase(),
        style: const TextStyle(
          fontFamily: 'Nunito',
          fontSize: 10,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.04 * 10,
          color: Colors.white,
        ),
      ),
    );
  }
}
