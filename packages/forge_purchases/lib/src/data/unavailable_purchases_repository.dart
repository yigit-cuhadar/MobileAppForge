import 'package:forge_core/forge_core.dart';

import '../domain/purchases_models.dart';
import '../domain/purchases_repository.dart';

/// No store: nobody is entitled and every store call fails with
/// [PurchaseFailureReason.storeUnavailable], but for a Customer Center the
/// app has not set up, which gives false.
class UnavailablePurchasesRepository implements PurchasesRepository {
  const UnavailablePurchasesRepository({required this._customerCenter});

  final bool _customerCenter;

  static const _unavailable = Err<Never>(
    PurchaseFailure(
      PurchaseFailureReason.storeUnavailable,
      'No purchases backend is configured',
    ),
  );

  @override
  Future<Result<void>> configure() async => const Ok(null);

  @override
  Future<Result<Entitlement>> identify(String userId) async =>
      const Ok(Entitlement.none());

  @override
  Future<Result<Entitlement>> reset() async => const Ok(Entitlement.none());

  /// The entitlement never changes, so nothing is emitted.
  @override
  Stream<Entitlement> watchEntitlement() => const Stream.empty();

  @override
  Future<Result<Entitlement>> refresh() async => const Ok(Entitlement.none());

  @override
  Future<Result<Offering>> offering() async => _unavailable;

  @override
  Future<Result<bool>> recordAdAttribution({required bool lookUp}) async =>
      const Ok(false);

  /// No store setup to tell.
  @override
  Future<Result<void>> trackPaywallImpression() async => const Ok(null);

  @override
  Future<Result<Entitlement>> purchase(Plan plan) async => _unavailable;

  @override
  Future<Result<Entitlement>> restore() async => _unavailable;

  @override
  Future<Result<Uri>> managementUrl() async => _unavailable;

  @override
  Future<Result<bool>> presentCustomerCenter() async =>
      _customerCenter ? _unavailable : const Ok(false);
}
