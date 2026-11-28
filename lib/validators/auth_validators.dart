/// Validation rules for the auth screens (Login, Create Account, Forgot
/// Password). Kept separate from the widgets so each rule is one
/// obvious place to check or change.
class AuthValidators {
  /// Private; this class is never instantiated.
  AuthValidators._();

  /// The pattern used to check an email's format.
  static final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  /// Whether [email] has a plausible "name@example.com" shape. This is a
  /// format check only — it doesn't confirm the address exists or is
  /// reachable.
  static bool isValidEmailFormat(String email) =>
      _emailPattern.hasMatch(email.trim());

  /// The password rule, matching the mockup's own copy exactly: at least 8
  /// characters, including at least one digit. Uppercase, lowercase and
  /// symbols are all allowed but never required — a password must not be
  /// rejected for containing them.
  static bool isValidPassword(String password) {
    return password.length >= 8 && password.contains(RegExp(r'[0-9]'));
  }

  /// Returns whether [password] and [confirmPassword] are equal and not
  /// empty.
  static bool passwordsMatch(String password, String confirmPassword) {
    return password.isNotEmpty && password == confirmPassword;
  }
}

/// Weak/Medium/Strong password strength, for the strength bar shown on
/// Create Account. A cosmetic signal only: never makes a password that
/// meets [AuthValidators.isValidPassword] fail, or vice versa.
enum PasswordStrength { weak, medium, strong }

/// Returns a password's cosmetic strength rating.
PasswordStrength passwordStrength(String password) {
  // Always weak when the password fails the real validation rule.
  if (!AuthValidators.isValidPassword(password)) return PasswordStrength.weak;

  // Counts how many character types the password uses.
  var varietyCount = 0;
  if (password.contains(RegExp(r'[a-z]'))) varietyCount++;
  if (password.contains(RegExp(r'[A-Z]'))) varietyCount++;
  if (password.contains(RegExp(r'[0-9]'))) varietyCount++;
  if (password.contains(RegExp(r'[^a-zA-Z0-9]'))) varietyCount++;

  final isLong = password.length >= 12;
  if (isLong && varietyCount >= 3) return PasswordStrength.strong;
  if (password.length >= 10 && varietyCount >= 3) {
    return PasswordStrength.strong;
  }
  return PasswordStrength.medium;
}
