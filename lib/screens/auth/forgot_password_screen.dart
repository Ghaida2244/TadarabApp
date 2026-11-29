import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../validators/auth_validators.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_error_banner.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/back_button_chip.dart';
import 'check_email_screen.dart';
import 'create_account_screen.dart';

/// Requests a password reset email. Shows a live success state once the
/// typed email is a valid format, before the request is even sent.
/// Pushes `check_email_screen.dart` after a successful send. Opened
/// from `login_screen.dart` and `create_account_screen.dart`'s email-
/// taken banner.
class ForgotPasswordScreen extends StatefulWidget {
  /// Builds the screen.
  const ForgotPasswordScreen({super.key, this.authService});

  /// Overridable for tests; defaults to the real Firebase-backed service.
  final AuthService? authService;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

/// Holds [ForgotPasswordScreen]'s form state and drives the reset request.
class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  /// The service actually used, resolved once.
  late final _authService = widget.authService ?? AuthService();

  /// The email field's text.
  final _emailController = TextEditingController();

  /// Whether Send reset link has been tapped at least once.
  bool _submitted = false;

  /// Whether a send request is in flight.
  bool _loading = false;

  /// The error banner's text, or null to show no banner.
  String? _sendErrorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  /// Whether the typed email is a valid format, regardless of [_submitted].
  bool get _isValidFormat =>
      AuthValidators.isValidEmailFormat(_emailController.text.trim());

  /// The email field's error, or null if there is none yet.
  String? get _emailError {
    if (!_submitted) return null;
    if (_emailController.text.trim().isEmpty) return 'Email is required';
    if (!_isValidFormat) return 'Enter a valid email, like name@example.com';
    return null;
  }

  /// The email field's state: success as soon as the format is valid,
  /// even before a submit attempt.
  AppFieldState get _fieldState {
    if (_emailError != null) return AppFieldState.error;
    if (_isValidFormat) return AppFieldState.success;
    return AppFieldState.empty;
  }

  /// Validates the field, sends the reset email, and pushes Check Your
  /// Email on success. Shows the error banner on failure.
  Future<void> _submit() async {
    setState(() => _submitted = true);
    if (_emailError != null) return;

    setState(() {
      _loading = true;
      _sendErrorMessage = null;
    });
    final email = _emailController.text.trim();
    try {
      await _authService.sendPasswordReset(email: email);
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) =>
              CheckEmailScreen(email: email, authService: widget.authService),
        ),
      );
      setState(() => _loading = false);
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _sendErrorMessage = e.message;
      });
    }
  }

  /// Builds the back chip, the email field, the Send reset link button,
  /// and the Create account/Back to log in links.
  @override
  Widget build(BuildContext context) {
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
              // Disabled while the request is in flight, so the chip ignores taps.
              BackButtonChip(
                onTap: () => Navigator.of(context).pop(),
                enabled: !_loading,
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        Text(
                          'Forgot password',
                          style: AppTypography.screenTitle,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          "Enter the email on your account and we'll send you a reset link.",
                          textAlign: TextAlign.center,
                          style: AppTypography.subtitle,
                        ),
                        const SizedBox(height: 20),
                        if (_sendErrorMessage != null) ...[
                          AppErrorBanner(
                            heading: 'Could not send the reset link',
                            body: _sendErrorMessage!,
                          ),
                          const SizedBox(height: 16),
                        ],
                        AppTextField(
                          label: 'Email',
                          hintText: 'Enter your email',
                          controller: _emailController,
                          leadingIcon: Icons.mail_outline,
                          keyboardType: TextInputType.emailAddress,
                          enabled: !_loading,
                          state: _fieldState,
                          errorText: _emailError,
                          // Rebuilds to refresh this field's border and
                          // error live.
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: 20),
                        AppButton(
                          label: 'Send reset link',
                          variant: AppButtonVariant.accent,
                          loading: _loading,
                          onPressed: _submit,
                        ),
                        // Shown only once the typed email is a valid
                        // format, same condition as the field's success
                        // state above.
                        if (_isValidFormat) ...[
                          const SizedBox(height: 20),
                          GestureDetector(
                            onTap: _loading
                                ? null
                                : () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const CreateAccountScreen(),
                                    ),
                                  ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  'Need an account? ',
                                  style: AppTypography.footerBody,
                                ),
                                Text('Create one', style: AppTypography.link),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        // Disabled while loading, same as the back chip
                        // above; dims to match via the color below.
                        GestureDetector(
                          onTap: _loading
                              ? null
                              : () => Navigator.of(context).pop(),
                          child: RichText(
                            textAlign: TextAlign.center,
                            text: TextSpan(
                              style: AppTypography.footerBody.copyWith(
                                color: _loading
                                    ? AppColors.textOnDisabled
                                    : null,
                              ),
                              children: [
                                const TextSpan(
                                  text: 'Remember your password? ',
                                ),
                                TextSpan(
                                  text: 'Back to log in',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    color: _loading
                                        ? AppColors.textOnDisabled
                                        : AppColors.red,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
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
