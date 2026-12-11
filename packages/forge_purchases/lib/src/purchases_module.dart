import 'package:flutter/foundation.dart';
import 'package:forge_core/forge_core.dart';
import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/ad_services_attribution.dart';
import 'data/fake_purchases_repository.dart';
import 'data/revenuecat_purchases_repository.dart';
import 'data/unavailable_purchases_repository.dart';
import 'domain/purchases_models.dart';
import 'domain/purchases_repository.dart';
import 'domain/purchases_usecases.dart';
import 'presentation/entitlement_cubit.dart';
import 'presentation/paywall_cubit.dart';

/// Where purchases go: RevenueCat, the in-memory fake, or nowhere.
sealed class PurchasesBackend {
  const PurchasesBackend();
}

/// RevenueCat public SDK keys (`appl_…`, `goog_…`); they are not secrets.
final class RevenueCatBackend extends PurchasesBackend {
  const RevenueCatBackend({
    required this.appleApiKey,
    required this.googleApiKey,
  });

  final String appleApiKey;
  final String googleApiKey;
}

/// The fake, offering [plans] and keeping its store account on the device
/// across launches. Its controls are on the registered
/// [FakePurchasesRepository].
final class FakeBackend extends PurchasesBackend {
  const FakeBackend(this.plans);

  final List<Plan> plans;
}

/// No store, e.g. a release build without store keys: nobody is entitled,
/// and the offering, purchases, restores and management fail with
/// [PurchaseFailureReason.storeUnavailable]; a Customer Center not set up
/// gives false instead.
final class UnavailableBackend extends PurchasesBackend {
  const UnavailableBackend();
}

/// Registers purchases for the app's single [entitlementId].
class PurchasesModule implements FeatureModule {
  const PurchasesModule({
    required this.entitlementId,
    required this.backend,
    this.customerCenter = false,
  });

  final String entitlementId;
  final PurchasesBackend backend;

  /// Whether the store setup has a Customer Center (RevenueCat's is on its
  /// Pro plan). RevenueCat gives no sign when it cannot load one, so without
  /// it `presentCustomerCenter` shows nothing and gives false, and the app
  /// opens the store's manage-subscription page instead.
  final bool customerCenter;

  @override
  void register(GetIt sl) {
    switch (backend) {
      case RevenueCatBackend(:final appleApiKey, :final googleApiKey):
        sl.registerLazySingleton<PurchasesRepository>(
          () => RevenueCatPurchasesRepository(
            apiKey: defaultTargetPlatform == TargetPlatform.android
                ? googleApiKey
                : appleApiKey,
            entitlementId: entitlementId,
            customerCenter: customerCenter,
            adServices: AdServicesAttribution(),
            preferences: SharedPreferencesAsync(),
          ),
        );
      case FakeBackend(:final plans):
        sl
          ..registerLazySingleton(
            () => FakePurchasesRepository(
              plans: plans,
              preferences: SharedPreferencesAsync(),
            ),
          )
          ..registerLazySingleton<PurchasesRepository>(
            () => sl<FakePurchasesRepository>(),
          );
      case UnavailableBackend():
        sl.registerLazySingleton<PurchasesRepository>(
          () => UnavailablePurchasesRepository(customerCenter: customerCenter),
        );
    }
    sl
      ..registerFactory(() => ConfigurePurchases(sl()))
      ..registerFactory(() => IdentifyPurchaser(sl()))
      ..registerFactory(() => ResetPurchaser(sl()))
      ..registerFactory(() => WatchEntitlement(sl()))
      ..registerFactory(() => GetOffering(sl()))
      ..registerFactory(() => RecordAdAttribution(sl()))
      ..registerFactory(() => PurchasePlan(sl()))
      ..registerFactory(() => RestorePurchases(sl()))
      ..registerFactory(() => RefreshEntitlement(sl()))
      ..registerFactory(() => GetManagementUrl(sl()))
      ..registerFactory(() => PresentCustomerCenter(sl()))
      ..registerFactory(() => TrackPaywallImpression(sl()))
      ..registerLazySingleton(
        () => EntitlementCubit(
          configure: sl(),
          watchEntitlement: sl(),
          identify: sl(),
          reset: sl(),
          refresh: sl(),
          getManagementUrl: sl(),
          presentCustomerCenter: sl(),
        ),
      )
      ..registerFactory(
        () => PaywallCubit(
          getOffering: sl(),
          purchasePlan: sl(),
          restorePurchases: sl(),
        ),
      );
  }
}
