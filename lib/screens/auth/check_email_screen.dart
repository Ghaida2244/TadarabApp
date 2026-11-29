import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/back_button_chip.dart';
import 'login_screen.dart';

/// How long Resend link stays disabled after a send, counting down from
/// here on every fresh send.
const _resendCooldown = Duration(seconds: 60);

/// Shown after a password reset request, whether or not [email] is
/// actually registered, so this screen never reveals that. Pushed only
/// from `forgot_password_screen.dart`.
class CheckEmailScreen extends StatefulWidget {
  /// Builds the screen for the email the reset was requested for.
  const CheckEmailScreen({super.key, required this.email, this.authService});

  /// The email the reset was requested for, shown back to the student.
  final String email;

  /// Overridable for tests; defaults to the real Firebase-backed service.
  final AuthService? authService;

  @override
  State<CheckEmailScreen> createState() => _CheckEmailScreenState();
}

/// Holds [CheckEmailScreen]'s resend cooldown and drives the resend request.
class _CheckEmailScreenState extends State<CheckEmailScreen> {
  /// The service actually used, resolved once.
  late final _authService = widget.authService ?? AuthService();

  /// Seconds left before Resend link is enabled again.
  late int _secondsRemaining = _resendCooldown.inSeconds;

  /// Ticks [_secondsRemaining] down once a second.
  Timer? _timer;

  /// Whether a resend request is in flight.
  bool _resending = false;

  /// The resend error's text, or null to show no error.
  String? _resendErrorMessage;

  @override
  void initState() {
    super.initState();
    _startCooldown();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Resets the cooldown to [_resendCooldown] and starts ticking it down.
  void _startCooldown() {
    _timer?.cancel();
    setState(() => _secondsRemaining = _resendCooldown.inSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsRemaining <= 1) {
        timer.cancel();
        setState(() => _secondsRemaining = 0);
      } else {
        setState(() => _secondsRemaining--);
      }
    });
  }

  /// Resends the reset email and restarts the cooldown on success. Shows
  /// an error below the Resend button on failure.
  Future<void> _resend() async {
    setState(() {
      _resending = true;
      _resendErrorMessage = null;
    });
    try {
      await _authService.sendPasswordReset(email: widget.email);
      if (!mounted) return;
      setState(() => _resending = false);
      _startCooldown();
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _resending = false;
        _resendErrorMessage = e.message;
      });
    }
  }

  /// Formats [seconds] as "m:ss", not hardcoded to a leading "0:", so a
  /// cooldown of a full minute or more does not render as the invalid
  /// "0:60".
  String _formatCooldown(int seconds) {
    final minutes = seconds ~/ 60;
    final remainingSeconds = seconds % 60;
    return '$minutes:${remainingSeconds.toString().padLeft(2, '0')}';
  }

  /// Returns to the Log In screen, removing every route up to the app's
  /// first one.
  void _backToLogIn() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => route.isFirst,
    );
  }

  /// Builds the success icon, the confirmation text, the cooldown notice,
  /// the Back to log in button, and the Resend link button.
  @override
  Widget build(BuildContext context) {
    final onCooldown = _secondsRemaining > 0;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xxl,
            AppSpacing.xl,
            AppSpacing.xxl,
            AppSpacing.xl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Unlike the other Auth screens' back chip, this one has
              // no `enabled` override, so it stays tappable even while
              // a resend request is in flight.
              BackButtonChip(onTap: _backToLogIn),
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          color: AppColors.successBackgroundStrong,
                          borderRadius: BorderRadius.circular(32),
                        ),
                        child: const Icon(
                          Icons.mail_outline,
                          size: 46,
                          color: AppColors.success,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Check your email',
                        style: AppTypography.screenTitleCompact,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      RichText(
                        textAlign: TextAlign.center,
                        text: TextSpan(
                          style: AppTypography.subtitle.copyWith(height: 1.6),
                          children: [
                            const TextSpan(
                              text: 'If an account exists, a reset link was sent to ',
                            ),
                            TextSpan(
                              text: widget.email,
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                color: AppColors.navy,
                              ),
                            ),
                            const TextSpan(text: '.'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 15,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.warningBackground,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.schedule,
                              size: 17,
                              color: AppColors.warningText,
                            ),
                            const SizedBox(width: 9),
                            Flexible(
                              child: Text(
                                onCooldown
                                    ? 'Nothing yet? Check spam, or resend in ${_formatCooldown(_secondsRemaining)}'
                                    : 'Nothing yet? Check spam.',
                                style: AppTypography.helper.copyWith(
                                  color: AppColors.warningText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_resendErrorMessage != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _resendErrorMessage!,
                          style: AppTypography.helper.copyWith(
                            color: AppColors.errorText,
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      AppButton(
                        label: 'Back to log in',
                        onPressed: _backToLogIn,
                      ),
                      const SizedBox(height: 14),
                      AppButton(
                        label: 'Resend link',
                        variant: AppButtonVariant.outlinedNeutral,
                        loading: _resending,
                        // Matches `flashcard_review_pass_screen.dart`'s
                        // Previous button look. `AppButton` only applies
                        // these while enabled and not loading, so this
                        // still dims during the cooldown and while the
                        // request is in flight.
                        activeBorderColor: AppColors.navy.withValues(alpha: 0.32),
                        activeTextColor: AppColors.navy,
                        activeShadowColor: AppColors.navy.withValues(alpha: 0.10),
                        onPressed: onCooldown ? null : _resend,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
