import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/student.dart';
import '../utils/error_messages.dart';

/// A user-facing auth failure. [message] is always safe to show directly —
/// callers don't need their own switch over Firebase error codes.
class AuthFailure implements Exception {
  /// Creates the failure with its [message], and [isEmailTaken] when the
  /// cause is a taken email.
  AuthFailure(this.message, {this.isEmailTaken = false});

  /// The failure's message, safe to show directly to the student.
  final String message;

  /// Set when account creation failed because the email is already
  /// registered — lets the Create Account screen show the special
  /// "log in instead / reset password" banner instead of a generic error.
  final bool isEmailTaken;

  @override
  String toString() => message;
}

/// The message [AuthService.signIn] throws for any credential-related
/// failure. Exposed so LoginScreen can render the design's specific "wrong
/// credentials" banner for this case and a generic one for anything else
/// (e.g. a network failure), rather than always showing this text.
const kWrongCredentialsMessage = 'Email or password is incorrect';

/// Wraps FirebaseAuth calls with error handling the auth screens can render
/// directly, per the NFR that every network/API call surfaces a clear,
/// actionable message rather than a raw exception or a silent failure.
class AuthService {
  /// Creates the service. [auth] and [firestore] can be replaced during
  /// testing; the real Firebase instances are used when not given.
  AuthService({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _authOverride = auth,
      _firestoreOverride = firestore;

  /// A test-supplied FirebaseAuth instance; null means use the real one.
  final FirebaseAuth? _authOverride;

  /// A test-supplied Firestore instance; null means use the real one.
  final FirebaseFirestore? _firestoreOverride;

  // Resolved lazily (not in the constructor) so building an auth screen
  // never depends on Firebase already being initialized — only actually
  // calling sign-in/create-account/etc. does.
  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;
  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;

  /// Streams the signed-in user, firing again whenever sign-in state changes.
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  /// The currently signed-in user, or null if nobody is signed in.
  User? get currentUser => _auth.currentUser;

  /// Signs the current user out.
  Future<void> signOut() => _auth.signOut();

  /// Returns the current user's Firebase ID token, needed as the
  /// `Authorization: Bearer <token>` header on every call to the
  /// generation service's /generate endpoint.
  Future<String?> getIdToken() {
    final user = _auth.currentUser;
    // No signed-in user means no token to return.
    return user == null ? Future.value(null) : user.getIdToken();
  }

  /// Signs in with email/password. On any credential-related failure this
  /// throws the same generic message regardless of which part was wrong,
  /// so the error can't be used to enumerate valid accounts.
  Future<void> signIn({required String email, required String password}) async {
    try {
      // Ask Firebase to check the email and password.
      await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      // The device could not reach Firebase.
      if (e.code == 'network-request-failed') {
        throw AuthFailure(kNetworkFailureMessage);
      }
      // Any of these means the email or password is wrong.
      if (const [
        'user-not-found',
        'wrong-password',
        'invalid-credential',
        'invalid-email',
      ].contains(e.code)) {
        throw AuthFailure(kWrongCredentialsMessage);
      }
      // Any other Firebase error falls back to a generic message.
      throw AuthFailure(kGenericFailureMessage);
    }
  }

  /// Creates an account, sets the display name, and writes the matching
  /// Student profile document (users/{uid}) — the account isn't usable by
  /// the rest of the app until that document exists.
  Future<void> createAccount({
    required String name,
    required String email,
    required String password,
  }) async {
    // Set inside the try block below; declared here so it is usable after
    // that call succeeds.
    UserCredential credential;
    try {
      // Create the Firebase Auth account.
      credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      // The device could not reach Firebase.
      if (e.code == 'network-request-failed') {
        throw AuthFailure(kNetworkFailureMessage);
      }
      // Flag this so Create Account can show the "log in instead" banner.
      if (e.code == 'email-already-in-use') {
        throw AuthFailure(
          '${email.trim()} is already registered.',
          isEmailTaken: true,
        );
      }
      // Either of these means the entered email or password is not valid.
      if (e.code == 'weak-password' || e.code == 'invalid-email') {
        throw AuthFailure(
          'That email or password isn\'t valid. Please check and try again.',
        );
      }
      // Any other Firebase error falls back to a generic message.
      throw AuthFailure(kGenericFailureMessage);
    }

    // Firebase returns the new user inside the credential.
    final user = credential.user;
    // Stop if sign-up somehow returned no user.
    if (user == null) throw AuthFailure(kGenericFailureMessage);

    // Save the student's name on the Firebase Auth profile too.
    await user.updateDisplayName(name.trim());

    // Build the student's profile document to write to Firestore.
    final student = Student(
      uid: user.uid,
      email: email.trim(),
      name: name.trim(),
    );
    try {
      // Write the student's profile document.
      await _firestore
          .collection('users')
          .doc(user.uid)
          .set(student.toFirestore());
    } on FirebaseException {
      // Any Firestore failure here is treated as a network problem.
      throw AuthFailure(kNetworkFailureMessage);
    }
  }

  /// Sends a password reset email. Deliberately treats "no account with
  /// this email" as success — surfacing it would let anyone probe which
  /// emails are registered, which is exactly what the Forgot Password
  /// design's "same confirmation either way" message is meant to prevent.
  Future<void> sendPasswordReset({required String email}) async {
    try {
      // Ask Firebase to send the reset email.
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      // Matches the doc comment above: a missing account looks like success.
      if (e.code == 'user-not-found') return;
      // The device could not reach Firebase.
      if (e.code == 'network-request-failed') {
        throw AuthFailure(kNetworkFailureMessage);
      }
      // The typed email is not a valid address.
      if (e.code == 'invalid-email') {
        throw AuthFailure('Enter a valid email, like name@example.com');
      }
      // Any other Firebase error falls back to a generic message.
      throw AuthFailure(kGenericFailureMessage);
    }
  }
}
