import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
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

/// Registers analytics consent, the sync status and account deletion.
///
/// Consent is the boolean at the dotted [consentField] of
/// `{consentCollection}/{uid}`. Deletion reads that document to see that the
/// server can be reached, then calls the callable [deleteFunction] in
/// [functionsRegion] (see [CallableAccountRepository]).
/// [collectUnanswered] is the value the app gave `initFirebase`, so the
/// consent switch shows what applies to a user who never answered. Needs
/// `AuthModule`, the [Telemetry] that `initFirebase` returned registered
/// by the app, and the app's [LocalAccountData] and [AccountEvents].
class AccountModule implements FeatureModule {
  const AccountModule({
    required this.consentCollection,
    required this.consentField,
    required this.deleteFunction,
    required this.functionsRegion,
    required this.collectUnanswered,
  });

  final String consentCollection;
  final String consentField;
  final String deleteFunction;
  final String functionsRegion;
  final bool collectUnanswered;

  @override
  void register(GetIt sl) {
    sl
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
          sl(),
          FirebaseFirestore.instance,
          function: deleteFunction,
          userCollection: consentCollection,
        ),
      )
      ..registerLazySingleton<SyncRepository>(
        () => FirestoreSyncRepository(FirebaseFirestore.instance),
      )
      ..registerFactory(() => WatchBackedUp(sl()))
      ..registerFactory(
        () => SyncStatusCubit(
          watchBackedUp: sl(),
          deletionUnderway: sl<DeletionUnderway>(),
        ),
      )
      ..registerFactory(() => WatchAnalyticsConsent(sl()))
      ..registerFactory(() => SaveAnalyticsConsent(sl()))
      ..registerFactory(() => FollowAnalyticsUser(sl()))
      ..registerFactory(() => ApplyAnalyticsConsent(sl()))
      ..registerLazySingleton(DeletionUnderway.new)
      ..registerFactory(
        () => DeleteUserAccount(sl(), sl(), sl(), sl(), sl<DeletionUnderway>()),
      )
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
