import 'package:forge_account/forge_account.dart';
import 'package:forge_core/forge_core.dart';
import 'package:get_it/get_it.dart';

import '../../app/functions_region.dart';
// functions:start
import 'data/device_account_data.dart';
import 'data/telemetry_account_events.dart';
// functions:end

/// Registers `forge_account` over `settings.analyticsConsent` of
// functions:start
/// `users/{uid}` and the callable `deleteAccount`. Needs `AuthModule` and
// functions:end
// no-functions:start
/// `users/{uid}`. Needs `AuthModule` and
// no-functions:end
/// the [Telemetry] `bootstrap` registers.
class AppAccountModule implements FeatureModule {
  const AppAccountModule();

  /// Where each user's analytics consent is stored; it must match
  /// `match /users/{uid}` in `firestore.rules`. Other features add their
  /// own fields to `settings` with merges, so neither overwrites the other.
  static const consentCollection = 'users';
  static const consentField = 'settings.analyticsConsent';

  /// Opt-in: a user who never answered is not collected for, and the
  /// consent switch shows off. `initFirebase` gets the same value.
  static const collectUnanswered = false;

  // functions:start
  /// The callable that deletes an account (`functions/src/index.ts`).
  // functions:end
  // no-functions:start
  /// Unused: this app has no Cloud Functions, but `AccountModule` requires
  /// a name for its callable.
  // no-functions:end
  static const deleteFunction = 'deleteAccount';

  @override
  void register(GetIt sl) {
    const AccountModule(
      consentCollection: consentCollection,
      consentField: consentField,
      deleteFunction: deleteFunction,
      functionsRegion: functionsRegion,
      collectUnanswered: collectUnanswered,
    ).register(sl);
    // functions:start
    sl
      ..registerLazySingleton<LocalAccountData>(() => const DeviceAccountData())
      ..registerLazySingleton<AccountEvents>(
        () => TelemetryAccountEvents(sl()),
      );
    // functions:end
  }
}
