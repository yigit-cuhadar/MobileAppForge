import 'dart:async';

import 'package:forge_core/forge_core.dart';
import 'package:forge_support/forge_support.dart';
import 'package:get_it/get_it.dart';

/// Registers forge_support's feedback form, with messages in [path].
/// Needs `AuthModule` for the current user, forge_device's `DeviceModule`
/// and the [Telemetry] `AppAccountModule` registers.
class FeedbackModule implements FeatureModule {
  const FeedbackModule();

  /// The id of each user's feedback collection; it must match
  /// `match /feedback/{id}` inside `match /users/{uid}` in
  /// `firestore.rules`.
  static const collection = 'feedback';

  /// User [uid]'s feedback collection.
  static String path(String uid) => 'users/$uid/$collection';

  /// Where the form was opened, stored with each message; the sources
  /// `firestore.rules` accepts.
  static const settingsSource = 'settings';
  static const sources = [settingsSource];

  static void _sent() => unawaited(sl<Telemetry>().logEvent('feedback_send'));

  @override
  void register(GetIt sl) =>
      const FeedbackFormModule(feedback: path, onSent: _sent).register(sl);
}
