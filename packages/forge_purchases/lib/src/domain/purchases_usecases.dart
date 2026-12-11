import 'package:forge_core/forge_core.dart';

import 'paywall_layout.dart';
import 'paywall_moment.dart';
import 'purchases_models.dart';
import 'purchases_repository.dart';

class ConfigurePurchases implements UseCase<void, NoParams> {
  const ConfigurePurchases(this._repository);
  final PurchasesRepository _repository;

  @override
  Future<Result<void>> call([NoParams params = const NoParams()]) =>
      _repository.configure();
}

class IdentifyPurchaser implements UseCase<Entitlement, String> {
  const IdentifyPurchaser(this._repository);
  final PurchasesRepository _repository;

  @override
  Future<Result<Entitlement>> call(String params) =>
      _repository.identify(params);
}

class ResetPurchaser implements UseCase<Entitlement, NoParams> {
  const ResetPurchaser(this._repository);
  final PurchasesRepository _repository;

  @override
  Future<Result<Entitlement>> call([NoParams params = const NoParams()]) =>
      _repository.reset();
}

class RefreshEntitlement implements UseCase<Entitlement, NoParams> {
  const RefreshEntitlement(this._repository);
  final PurchasesRepository _repository;

  @override
  Future<Result<Entitlement>> call([NoParams params = const NoParams()]) =>
      _repository.refresh();
}

class WatchEntitlement {
  const WatchEntitlement(this._repository);
  final PurchasesRepository _repository;

  Stream<Entitlement> call() => _repository.watchEntitlement();
}

class GetOffering implements UseCase<Offering, NoParams> {
  const GetOffering(this._repository);
  final PurchasesRepository _repository;

  @override
  Future<Result<Offering>> call([NoParams params = const NoParams()]) =>
      _repository.offering();
}

class RecordAdAttribution {
  const RecordAdAttribution(this._repository);
  final PurchasesRepository _repository;

  Future<Result<bool>> call({required bool lookUp}) =>
      _repository.recordAdAttribution(lookUp: lookUp);
}

class TrackPaywallImpression implements UseCase<void, NoParams> {
  const TrackPaywallImpression(this._repository);
  final PurchasesRepository _repository;

  @override
  Future<Result<void>> call([NoParams params = const NoParams()]) =>
      _repository.trackPaywallImpression();
}

class PurchasePlan implements UseCase<Entitlement, Plan> {
  const PurchasePlan(this._repository);
  final PurchasesRepository _repository;

  @override
  Future<Result<Entitlement>> call(Plan params) => _repository.purchase(params);
}

class RestorePurchases implements UseCase<Entitlement, NoParams> {
  const RestorePurchases(this._repository);
  final PurchasesRepository _repository;

  @override
  Future<Result<Entitlement>> call([NoParams params = const NoParams()]) =>
      _repository.restore();
}

class GetManagementUrl implements UseCase<Uri, NoParams> {
  const GetManagementUrl(this._repository);
  final PurchasesRepository _repository;

  @override
  Future<Result<Uri>> call([NoParams params = const NoParams()]) =>
      _repository.managementUrl();
}

class PresentCustomerCenter implements UseCase<bool, NoParams> {
  const PresentCustomerCenter(this._repository);
  final PurchasesRepository _repository;

  @override
  Future<Result<bool>> call([NoParams params = const NoParams()]) =>
      _repository.presentCustomerCenter();
}

/// Whether the current offering's paywall cannot be closed: its metadata
/// says it is not [offeringDismissible].
class GetOfferingHard implements UseCase<bool, NoParams> {
  const GetOfferingHard(this._offering);
  final GetOffering _offering;

  @override
  Future<Result<bool>> call([NoParams params = const NoParams()]) async =>
      (await _offering()).map(
        (offering) => !offeringDismissible(offering.metadata),
      );
}

/// The free trial of the first plan, in the offering's order, that has
/// one; null when none has.
class GetTrial implements UseCase<OfferPeriod?, NoParams> {
  const GetTrial(this._offering);
  final GetOffering _offering;

  @override
  Future<Result<OfferPeriod?>> call([
    NoParams params = const NoParams(),
  ]) async => (await _offering()).map(
    (offering) => offering.plans.map((plan) => plan.trial).nonNulls.firstOrNull,
  );
}

/// This session's paywall layout: the code [read] gives (the app's Remote
/// Config key), [PaywallLayout.cards] for an unknown or empty one; an
/// override's layout wins.
class GetPaywallLayout {
  const GetPaywallLayout(this._read, {this._override});
  final String Function() _read;
  final PaywallLayoutOverride? _override;

  PaywallLayout call() {
    if (_override?.layout case final layout?) return layout;
    final code = _read();
    return PaywallLayout.values.firstWhere(
      (layout) => layout.code == code,
      orElse: () => PaywallLayout.cards,
    );
  }
}
