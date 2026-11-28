import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'screens/auth/welcome_screen.dart';
import 'screens/home/home_screen.dart';
import 'screens/quiz/quiz_navigation.dart';
import 'services/auth_service.dart';
import 'theme/app_theme.dart';

/// The app's entry point. Starts the app with [TadarabApp].
void main() {
  runApp(const TadarabApp());
}

/// The root widget. Builds `MaterialApp` with `_FirebaseBootstrap` as its
/// home, so no screen that depends on Auth, Firestore, or Storage runs
/// before Firebase has finished initializing.
class TadarabApp extends StatelessWidget {
  /// Builds the app.
  const TadarabApp({super.key});

  /// Builds `MaterialApp` with the app's theme, route observer, and
  /// [_FirebaseBootstrap] as the home screen.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tadarab',
      theme: AppTheme.themeData,
      // Lets the Quiz Sessions screen reload reliably when the student
      // returns to it, regardless of how many navigation steps happened
      // in the quiz flow above it.
      navigatorObservers: [quizSessionsRouteObserver],
      home: const _FirebaseBootstrap(),
    );
  }
}

/// Waits for Firebase to initialize and shows a retry option on
/// failure, rather than a frozen or silently broken screen.
class _FirebaseBootstrap extends StatefulWidget {
  /// Builds the bootstrap screen.
  const _FirebaseBootstrap();

  @override
  State<_FirebaseBootstrap> createState() => _FirebaseBootstrapState();
}

/// Holds [_FirebaseBootstrap]'s Firebase initialization future.
class _FirebaseBootstrapState extends State<_FirebaseBootstrap> {
  /// The in-progress or completed Firebase initialization.
  late Future<FirebaseApp> _initialization;

  /// Starts initializing Firebase when this widget is created.
  @override
  void initState() {
    super.initState();
    _initialization = Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }

  /// Restarts Firebase initialization after a failure.
  void _retry() {
    setState(() {
      _initialization = Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    });
  }

  /// Shows a spinner while initializing, a retry screen on failure, or
  /// [_AuthGate] once ready.
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<FirebaseApp>(
      future: _initialization,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Could not connect to Tadarab services.'),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _retry,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        return const _AuthGate();
      },
    );
  }
}

/// Routes between the signed-out auth flow and the signed-in app.
class _AuthGate extends StatelessWidget {
  /// Builds the gate.
  const _AuthGate();

  /// Shows a spinner while the sign-in state loads, then
  /// [WelcomeScreen] if signed out or [HomeScreen] if signed in.
  @override
  Widget build(BuildContext context) {
    final authService = AuthService();
    return StreamBuilder<User?>(
      stream: authService.authStateChanges,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final user = snapshot.data;
        if (user == null) return const WelcomeScreen();
        return HomeScreen(
          uid: user.uid,
          onSignOut: () => authService.signOut(),
        );
      },
    );
  }
}
