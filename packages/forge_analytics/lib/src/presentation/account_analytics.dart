import 'dart:async';

import 'package:forge_auth/forge_auth.dart';
import 'package:forge_core/forge_core.dart';

import '../domain/sign_in_method.dart';

/// Follows the signed-in user in analytics and keeps the user property
/// `account` (`guest`, or the [SignInMethod]'s name, [signInMethodOf]) in
/// step, and logs Google Analytics' recommended `sign_up` when a guest
/// links an account and `login` when another account is signed in to,
/// each with its `method`, told apart on the auth user stream. The user
/// at start, and a sign-out to a new guest, are neither.
///
/// A new user is followed here before anything is logged for them, so
/// their events are held for their consent and sent under their id,
/// whichever listener of the auth stream runs first. Create it before
/// anything is logged; [cancel] stops it.
class AccountAnalytics {
  AccountAnalytics({
    required WatchAuthUser watchAuthUser,
    required this._telemetry,
  }) {
    _subscription = watchAuthUser().listen(_userChanged);
  }

  final Telemetry _telemetry;
  late final StreamSubscription<AuthUser?> _subscription;

  /// The last auth user seen, once one was.
  AuthUser? _user;
  bool _userSeen = false;

  void _userChanged(AuthUser? user) {
    final previous = _user;
    final seen = _userSeen;
    _user = user;
    _userSeen = true;
    if (user == null) return;
    if (previous?.id != user.id) unawaited(_telemetry.follow(user.id));
    final method = signInMethodOf(user);
    if (previous?.id != user.id || previous?.isAnonymous != user.isAnonymous) {
      unawaited(_telemetry.setUserProperty('account', method?.name ?? 'guest'));
    }
    if (!seen || previous == null || method == null) return;
    if (previous.id == user.id) {
      if (previous.isAnonymous) unawaited(_log('sign_up', method));
    } else {
      unawaited(_log('login', method));
    }
  }

  Future<void> _log(String event, SignInMethod method) =>
      _telemetry.logEvent(event, {'method': method.name});

  Future<void> cancel() => _subscription.cancel();
}
