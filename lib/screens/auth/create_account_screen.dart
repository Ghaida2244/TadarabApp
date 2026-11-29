import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../validators/auth_validators.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_error_banner.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/back_button_chip.dart';
import '../../widgets/password_strength_bar.dart';
import 'forgot_password_screen.dart';
import 'login_screen.dart';

/// Creates a new student account: name, email, password with a strength
/// bar, confirm password, and a link to log in instead. Opened from
/// `welcome_screen.dart`, `login_screen.dart`, and
/// `forgot_password_screen.dart`'s "Need an account?" link.
class CreateAccountScreen extends StatefulWidget {
  /// Builds the screen.
  const CreateAccountScreen({super.key, this.authService});

  /// Overridable for tests; defaults to the real Firebase-backed service.
  final AuthService? authService;

  @override
  State<CreateAccountScreen> createState() => _CreateAccountScreenState();
}

/// Holds [CreateAccountScreen]'s form state and drives account creation.
class _CreateAccountScreenState extends State<CreateAccountScreen> {
  /// The service actually used, resolved once.
  late final _authService = widget.authService ?? AuthService();

  /// The full name field's text.
  final _nameController = TextEditingController();

  /// The email field's text.
  final _emailController = TextEditingController();

  /// The password field's text.
  final _passwordController = TextEditingController();

  /// The confirm-password field's text.
  final _confirmController = TextEditingController();

  /// Tracks focus on the email field, to validate its format on blur.
  final _emailFocus = FocusNode();

  /// Whether Create Account has been tapped at least once.
  bool _submitted = false;

  /// Whether the email field has lost focus at least once.
  bool _emailTouched = false;

  /// Whether the password field's text is hidden.
  bool _obscurePassword = true;

  /// Whether the confirm-password field's text is hidden.
  bool _obscureConfirm = true;

  /// Whether a create-account request is in flight.
  bool _loading = false;

  /// The error banner's text, or null to show no banner.
  String? _serverErrorMessage;

  /// Whether the current [_serverErrorMessage] is for a taken email.
  bool _emailTaken = false;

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
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    _emailFocus.dispose();
    super.dispose();
  }

  /// The full name field's error, or null if there is none yet.
  String? get _nameError => _submitted && _nameController.text.trim().isEmpty
      ? 'Full name is required'
      : null;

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
    final password = _passwordController.text;
    if (_submitted && password.isEmpty) return 'Password is required';
    if (_submitted &&
        password.isNotEmpty &&
        !AuthValidators.isValidPassword(password)) {
      return 'Use at least 8 characters, including a number';
    }
    return null;
  }

  /// The confirm-password field's error, or null if there is none yet.
  String? get _confirmError {
    final confirm = _confirmController.text;
    if (_submitted && confirm.isEmpty) return 'Please re-enter your password';
    if (_submitted &&
        confirm.isNotEmpty &&
        !AuthValidators.passwordsMatch(_passwordController.text, confirm)) {
      return "Passwords don't match";
    }
    return null;
  }

  /// Whether the two password fields currently agree, independent of
  /// [_submitted]: the green border should appear as soon as they match,
  /// not only after a submit attempt.
  bool get _confirmMatches =>
      _confirmController.text.isNotEmpty &&
      AuthValidators.passwordsMatch(
        _passwordController.text,
        _confirmController.text,
      );

  /// Returns the field state for the given text and error.
  AppFieldState _stateFor(String value, String? error) {
    if (error != null) return AppFieldState.error;
    if (value.isNotEmpty) return AppFieldState.filled;
    return AppFieldState.empty;
  }

  /// Validates the fields, creates the account, and pops back to the
  /// app's first route on success. Shows the error banner, and the
  /// email-taken actions when relevant, on failure.
  Future<void> _submit() async {
    setState(() {
      _submitted = true;
      _emailTouched = true;
    });
    if (_nameError != null ||
        _emailError != null ||
        _passwordError != null ||
        _confirmError != null) {
      return;
    }

    setState(() {
      _loading = true;
      _serverErrorMessage = null;
      _emailTaken = false;
    });
    try {
      await _authService.createAccount(
        name: _nameController.text,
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
        _emailTaken = e.isEmailTaken;
      });
    }
  }

  /// Builds the back chip, the error banner, the name/email/password/
  /// confirm fields, the Create Account button, and the log-in link.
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Disabled while the request is in flight, so the chip ignores taps.
              BackButtonChip(
                onTap: () => Navigator.of(context).pop(),
                enabled: !_loading,
              ),
              const SizedBox(height: 18),
              Text('Create Account', style: AppTypography.screenTitle),
              const SizedBox(height: 5),
              Text(
                'Start your learning journey today',
                style: AppTypography.subtitle,
              ),
              const SizedBox(height: 18),
              // A taken email gets its own heading and Log in/Reset
              // password actions; any other failure shows the generic
              // heading with the service's own message as the body.
              if (_serverErrorMessage != null) ...[
                AppErrorBanner(
                  heading: _emailTaken
                      ? 'An account already uses this email'
                      : 'Could not create your account',
                  body: _serverErrorMessage!,
                  actions: _emailTaken
                      ? [
                          GestureDetector(
                            onTap: () => Navigator.of(context).pushReplacement(
                              MaterialPageRoute(
                                builder: (_) => const LoginScreen(),
                              ),
                            ),
                            child: Text(
                              'Log in instead',
                              style: AppTypography.link.copyWith(
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          GestureDetector(
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const ForgotPasswordScreen(),
                              ),
                            ),
                            child: Text(
                              'Reset password',
                              style: AppTypography.link.copyWith(
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                        ]
                      : null,
                ),
                const SizedBox(height: 14),
              ],
              AppTextField(
                label: 'Full name',
                hintText: 'Enter your name',
                controller: _nameController,
                leadingIcon: Icons.person_outline,
                enabled: !_loading,
                state: _stateFor(_nameController.text, _nameError),
                errorText: _nameError,
                // Rebuilds to refresh this field's border and error live.
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: AppSpacing.md),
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
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Password',
                hintText: 'Create a password',
                controller: _passwordController,
                leadingIcon: Icons.lock_outline,
                obscureText: _obscurePassword,
                enabled: !_loading,
                state: _stateFor(_passwordController.text, _passwordError),
                // No errorText here: the error, helper text, or strength
                // bar for this field are shown below it instead.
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
                // Rebuilds to refresh this field's border and strength
                // bar live.
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: AppSpacing.xs),
              // While empty, shows the requirement hint or its own error
              // instead of the strength bar; once there is text, shows
              // the strength bar and, if invalid, the error below it.
              if (_passwordController.text.isEmpty)
                if (_passwordError != null)
                  InlineFieldError(_passwordError!)
                else
                  Text(
                    'At least 8 characters, with a number.',
                    style: AppTypography.helper,
                  )
              else ...[
                PasswordStrengthBar(password: _passwordController.text),
                if (_passwordError != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  InlineFieldError(_passwordError!),
                ],
              ],
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Re-enter password',
                hintText: 'Re-enter your password',
                controller: _confirmController,
                leadingIcon: Icons.lock_outline,
                obscureText: _obscureConfirm,
                enabled: !_loading,
                state: _stateFor(_confirmController.text, _confirmError),
                errorText: _confirmError,
                // Error always keeps priority (it's already baked into
                // `state` above); only draw the green border once there's
                // no error AND the two fields actually match.
                borderColorOverride: _confirmError == null && _confirmMatches
                    ? AppColors.success
                    : null,
                // Toggles the password's visibility; the icon shows the
                // action, not the current state.
                trailing: GestureDetector(
                  onTap: () =>
                      setState(() => _obscureConfirm = !_obscureConfirm),
                  child: Icon(
                    _obscureConfirm
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 19,
                    color: AppColors.textSecondary,
                  ),
                ),
                // Rebuilds to refresh this field's border, error, and
                // match state live.
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 24),
              AppButton(
                label: 'Create Account',
                loadingLabel: 'Creating your account…',
                loading: _loading,
                onPressed: _submit,
              ),
              const SizedBox(height: 18),
              // Disabled while loading, same as the back chip above;
              // dims to match via the color below.
              Center(
                child: GestureDetector(
                  onTap: _loading
                      ? null
                      : () => Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder: (_) => const LoginScreen(),
                          ),
                        ),
                  child: RichText(
                    textAlign: TextAlign.center,
                    text: TextSpan(
                      style: AppTypography.footerBody.copyWith(
                        color: _loading ? AppColors.textOnDisabled : null,
                      ),
                      children: [
                        const TextSpan(text: 'Already have an account? '),
                        TextSpan(
                          text: 'Sign in',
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
              ),
            ],
          ),
        ),
      ),
    );
  }
}
