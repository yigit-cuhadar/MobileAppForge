import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:forge_core/forge_core.dart';
import 'package:get_it/get_it.dart';

import 'data/callable_account_repository.dart';
import 'data/firestore_consent_repository.dart';
import 'data/firestore_sync_repository.dart';
import 'domain/account_repository.dart';
import 'domain/account_usecases.dart';
import 'domain/consent_repository.dart';
import 'domain/sync_repository.dart';
import 'presentation/consent_cubit.dart';
import 'presentation/delete_account_cubit.dart';
import 'presentation/sync_status_cubit.dart';

/// Registers analytics consent, the sync status and account deletion, and
/// the [telemetry] that `forge_firebase`'s `initFirebase` returned.
///
/// Consent is the boolean at the dotted [consentField] of
/// `{consentCollection}/{uid}`. Deletion calls the callable [deleteFunction]
/// in [functionsRegion] (see [CallableAccountRepository]).
/// [collectUnanswered] is the value the app gave `initFirebase`, so the
/// consent switch shows what applies to a user who never answered. Needs
/// `AuthModule`, and the app's [LocalAccountData] and [AccountEvents].
class AccountModule implements FeatureModule {
  const AccountModule({
    required this.telemetry,
    required this.consentCollection,
    required this.consentField,
    required this.deleteFunction,
    required this.functionsRegion,
    required this.collectUnanswered,
  });

  final Telemetry telemetry;
  final String consentCollection;
  final String consentField;
  final String deleteFunction;
  final String functionsRegion;
  final bool collectUnanswered;

  @override
  void register(GetIt sl) {
    sl
      ..registerSingleton<Telemetry>(telemetry)
      ..registerLazySingleton<ConsentRepository>(
        () => FirestoreConsentRepository(
          FirebaseFirestore.instance,
          collection: consentCollection,
          field: consentField,
        ),
      )
      ..registerLazySingleton<AccountRepository>(
        () => CallableAccountRepository(
          FirebaseFunctions.instanceFor(region: functionsRegion),
          FirebaseAuth.instance,
          FirebaseFirestore.instance,
          function: deleteFunction,
        ),
      )
      ..registerLazySingleton<SyncRepository>(
        () => FirestoreSyncRepository(FirebaseFirestore.instance),
      )
      ..registerFactory(() => WatchBackedUp(sl()))
      ..registerFactory(() => SyncStatusCubit(watchBackedUp: sl()))
      ..registerFactory(() => WatchAnalyticsConsent(sl()))
      ..registerFactory(() => SaveAnalyticsConsent(sl()))
      ..registerFactory(() => FollowAnalyticsUser(sl()))
      ..registerFactory(() => ApplyAnalyticsConsent(sl()))
      ..registerLazySingleton(DeletionUnderway.new)
      ..registerFactory(() => DeleteUserAccount(sl(), sl(), sl(), sl()))
      ..registerLazySingleton(
        () => ConsentCubit(
          watchAuthUser: sl(),
          getCurrentUser: sl(),
          deletionUnderway: sl<DeletionUnderway>(),
          watchConsent: sl(),
          saveConsent: sl(),
          followUser: sl(),
          applyConsent: sl(),
          collectUnanswered: collectUnanswered,
        ),
      )
      ..registerFactory(
        () => DeleteAccountCubit(
          getCurrentUser: sl(),
          deleteAccount: sl(),
          reauthenticate: sl(),
          reauthenticateWithProvider: sl(),
          reauthenticateWithAppleCode: sl(),
          underway: sl(),
        ),
      );
  }
}
