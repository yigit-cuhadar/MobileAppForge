import 'package:forge_account/forge_account.dart';
import 'package:forge_core/forge_core.dart';
import 'package:get_it/get_it.dart';

import '../../app/functions_region.dart';
import 'data/device_account_data.dart';
import 'data/telemetry_account_events.dart';

/// Registers `forge_account` over `settings.analyticsConsent` of
/// `users/{uid}` and the callable `deleteAccount`. Needs `AuthModule` and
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

  /// The callable that deletes an account (`functions/src/index.ts`).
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
    sl
      ..registerLazySingleton<LocalAccountData>(() => const DeviceAccountData())
      ..registerLazySingleton<AccountEvents>(
        () => TelemetryAccountEvents(sl()),
      );
  }
}
