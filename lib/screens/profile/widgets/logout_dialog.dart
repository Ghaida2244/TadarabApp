import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/confirm_dialog.dart';

/// The confirmation dialog's title.
const kLogOutTitle = 'Log out of Tadarab?';

/// The confirmation dialog's body.
const kLogOutBody =
    'Your courses, points and sessions stay safe. You will just need to '
    'sign in again.';

/// Asks the student to confirm before logging out. Resolves to true only
/// when the student confirms; cancelling or dismissing by tapping outside
/// both resolve to false, so a caller can treat anything but true as
/// "stay signed in". Opened only from `profile_screen.dart`'s Log Out row.
Future<bool> showLogOutDialog(BuildContext context) {
  return showConfirmDialog(
    context,
    title: kLogOutTitle,
    message: kLogOutBody,
    confirmLabel: 'Log out',
    cancelLabel: 'Stay signed in',
    icon: Icons.logout,
    iconColor: AppColors.red,
    iconBackgroundColor: AppColors.errorBannerBackground,
  );
}
