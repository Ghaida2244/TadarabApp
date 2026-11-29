import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import 'create_account_screen.dart';
import 'login_screen.dart';

/// The app's entry point for a signed-out student: logo, tagline, and
/// the two ways in (Log In or Create Account). Shown by `main.dart`
/// whenever no user is signed in.
class WelcomeScreen extends StatelessWidget {
  /// Builds the screen.
  const WelcomeScreen({super.key});

  /// Builds the logo and tagline, and the Log In/Create Account buttons.
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xxl,
            0,
            AppSpacing.xxl,
            AppSpacing.xxxl,
          ),
          child: Column(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Image.asset(
                      'assets/images/tadarab_logo.png',
                      width: 254,
                      height: 248,
                    ),
                    const SizedBox(height: 22),
                    Text(
                      'Study smarter, not harder',
                      style: AppTypography.promoTitle,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Your lectures, your questions, your pace.',
                      textAlign: TextAlign.center,
                      style: AppTypography.subtitle,
                    ),
                  ],
                ),
              ),
              Column(
                children: [
                  AppButton(
                    label: 'Log In',
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppButton(
                    label: 'Create Account',
                    variant: AppButtonVariant.outlinedBrand,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const CreateAccountScreen(),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
