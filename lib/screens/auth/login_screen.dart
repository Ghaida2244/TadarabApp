import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../validators/auth_validators.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_error_banner.dart';
import '../../widgets/app_text_field.dart';
import 'create_account_screen.dart';
import 'forgot_password_screen.dart';

/// Logs an existing student in: email, password, Forgot password, and a
/// link to Create Account. Opened from `welcome_screen.dart`,
/// `create_account_screen.dart`, and `check_email_screen.dart`'s "Back to
/// log in" button.
class LoginScreen extends StatefulWidget {
  /// Builds the screen.
  const LoginScreen({super.key, this.authService});

  /// Overridable for tests; defaults to the real Firebase-backed service.
  final AuthService? authService;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

/// Holds [LoginScreen]'s form state and drives sign-in.
class _LoginScreenState extends State<LoginScreen> {
  /// The service actually used, resolved once.
  late final _authService = widget.authService ?? AuthService();

  /// The email field's text.
  final _emailController = TextEditingController();

  /// The password field's text.
  final _passwordController = TextEditingController();

  /// Tracks focus on the email field, to validate its format on blur.
  final _emailFocus = FocusNode();

  /// Whether Log In has been tapped at least once.
  bool _submitted = false;

  /// Whether the email field has lost focus at least once.
  bool _emailTouched = false;

  /// Whether the password field's text is hidden.
  bool _obscurePassword = true;

  /// Whether a sign-in request is in flight.
  bool _loading = false;

  /// The error banner's text, or null to show no banner.
  String? _serverErrorMessage;

  @override
  void initState() {
    super.initState();
    // Marks the email field touched once it has been focused and left,
    // so its format error shows on blur rather than while still typing.
    _emailFocus.addListener(() {
      if (!_emailFocus.hasFocus) setState(() => _emailTouched = true);
    });
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocus.dispose();
    super.dispose();
  }

  /// The email field's error, or null if there is none yet.
  String? get _emailError {
    final email = _emailController.text.trim();
    if (_submitted && email.isEmpty) return 'Email is required';
    if ((_submitted || _emailTouched) &&
        email.isNotEmpty &&
        !AuthValidators.isValidEmailFormat(email)) {
      return 'Enter a valid email, like name@example.com';
    }
    return null;
  }

  /// The password field's error, or null if there is none yet.
  String? get _passwordError {
    if (_submitted && _passwordController.text.isEmpty) {
      return 'Password is required';
    }
    return null;
  }

  /// Returns the field state for the given text and error.
  AppFieldState _stateFor(String value, String? error) {
    if (error != null) return AppFieldState.error;
    if (value.isNotEmpty) return AppFieldState.filled;
    return AppFieldState.empty;
  }

  /// Validates the fields, signs in, and pops back to the app's first
  /// route on success. Shows the error banner on failure.
  Future<void> _submit() async {
    setState(() {
      _submitted = true;
      _emailTouched = true;
    });
    if (_emailError != null || _passwordError != null) return;

    setState(() {
      _loading = true;
      _serverErrorMessage = null;
    });
    try {
      await _authService.signIn(
        email: _emailController.text,
        password: _passwordController.text,
      );
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _serverErrorMessage = e.message;
      });
    }
  }

  /// Builds the logo, the error banner, the email/password fields, the
  /// Forgot password link, the Log In button, and the Create Account link.
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xxl,
            AppSpacing.xl,
            AppSpacing.xxl,
            AppSpacing.xl,
          ),
          child: Column(
            children: [
              const SizedBox(height: 20),
              Image.asset(
                'assets/images/tadarab_logo.png',
                width: 145,
                height: 135,
              ),
              const SizedBox(height: 12),
              Text('Welcome back', style: AppTypography.screenTitleCompact),
              const SizedBox(height: 8),
              Text(
                'Log in to continue your learning journey',
                style: AppTypography.subtitle,
              ),
              const SizedBox(height: 22),
              // Wrong credentials gets its own heading and a reset-
              // password hint; any other failure shows the generic
              // heading with the service's own message as the body.
              if (_serverErrorMessage != null) ...[
                AppErrorBanner(
                  heading: _serverErrorMessage == kWrongCredentialsMessage
                      ? kWrongCredentialsMessage
                      : "Couldn't sign in",
                  body: _serverErrorMessage == kWrongCredentialsMessage
                      ? 'Check them and try again, or reset your password.'
                      : _serverErrorMessage!,
                ),
                const SizedBox(height: 20),
              ],
              AppTextField(
                label: 'Email',
                hintText: 'Enter your email',
                controller: _emailController,
                focusNode: _emailFocus,
                leadingIcon: Icons.mail_outline,
                keyboardType: TextInputType.emailAddress,
                enabled: !_loading,
                state: _stateFor(_emailController.text, _emailError),
                errorText: _emailError,
                // Rebuilds to refresh this field's border and error live.
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppTextField(
                label: 'Password',
                hintText: 'Enter your password',
                controller: _passwordController,
                leadingIcon: Icons.lock_outline,
                obscureText: _obscurePassword,
                enabled: !_loading,
                state: _stateFor(_passwordController.text, _passwordError),
                errorText: _passwordError,
                // Toggles the password's visibility; the icon shows the
                // action, not the current state.
                trailing: GestureDetector(
                  onTap: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  child: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 19,
                    color: AppColors.textSecondary,
                  ),
                ),
                // Rebuilds to refresh this field's border and error live.
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              // Disabled while a sign-in request is in flight, so the link ignores taps.
              Align(
                alignment: Alignment.centerRight,
                child: GestureDetector(
                  onTap: _loading
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const ForgotPasswordScreen(),
                          ),
                        ),
                  child: Text('Forgot password?', style: AppTypography.link),
                ),
              ),
              const SizedBox(height: 22),
              AppButton(
                label: 'Log In',
                loadingLabel: 'logging in…',
                loading: _loading,
                onPressed: _submit,
              ),
              const SizedBox(height: 18),
              // Disabled while loading, same as the Forgot password link
              // above; dims to match via the color below.
              GestureDetector(
                onTap: _loading
                    ? null
                    : () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const CreateAccountScreen(),
                        ),
                      ),
                child: RichText(
                  textAlign: TextAlign.center,
                  text: TextSpan(
                    style: AppTypography.footerBody.copyWith(
                      color: _loading ? AppColors.textOnDisabled : null,
                    ),
                    children: [
                      const TextSpan(text: 'New to Tadarab? '),
                      TextSpan(
                        text: 'Create an account',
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
    );
  }
}
