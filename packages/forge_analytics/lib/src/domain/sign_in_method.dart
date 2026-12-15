import 'package:forge_auth/forge_auth.dart';

/// How [user] signs in; null for a guest. An account with several ways
/// names one: Apple, then Google, then email.
SignInMethod? signInMethodOf(AuthUser user) {
  if (user.isAnonymous) return null;
  for (final method in const [
    SignInMethod.apple,
    SignInMethod.google,
    SignInMethod.email,
  ]) {
    if (user.signInMethods.contains(method)) return method;
  }
  return null;
}
