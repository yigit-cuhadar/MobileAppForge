import 'package:flutter/foundation.dart';
import 'package:forge_core/forge_core.dart';

import '../domain/paywall_moment.dart';
import '../domain/purchases_models.dart';
import '../domain/purchases_usecases.dart';
import 'paywall_cubit.dart';

/// A [PaywallCubit] that tells the app what happened on it, e.g. for
/// analytics: [viewed] once the plans first show to a user not entitled
/// ([isEntitled] false; an entitled user's paywall closes at once), then
/// [purchased] and [restored]. Where [offeringDecides], the offering's
/// metadata says whether it may be closed ([closable]).
abstract class TrackedPaywallCubit extends PaywallCubit {
  TrackedPaywallCubit({
    required GetOffering getOffering,
    required PurchasePlan purchasePlan,
    required RestorePurchases restorePurchases,
    required bool Function() isEntitled,
    required bool offeringDecides,
  }) : this._(
         _KeptOffering(getOffering),
         purchasePlan: purchasePlan,
         restorePurchases: restorePurchases,
         isEntitled: isEntitled,
         offeringDecides: offeringDecides,
       );

  TrackedPaywallCubit._(
    this._offering, {
    required super.purchasePlan,
    required super.restorePurchases,
    required this._isEntitled,
    required this._offeringDecides,
  }) : super(getOffering: _offering);

  final _KeptOffering _offering;
  final bool Function() _isEntitled;
  final bool _offeringDecides;
  bool _viewed = false;

  /// Whether the user can close the paywall. Always, but where the
  /// offering decides, as its metadata says ([offeringDismissible]): not
  /// until it is known, and always when it could not be loaded.
  bool get closable =>
      !_offeringDecides ||
      state.status == PaywallStatus.loadFailed ||
      state.status != PaywallStatus.loading &&
          offeringDismissible(state.metadata);

  /// The plans showed for the first time to a user not entitled;
  /// [offeringId] is the shown [Offering.id].
  @protected
  void viewed(String? offeringId);

  /// [plan] was bought and its entitlement is active.
  @protected
  void purchased(Plan plan);

  /// A restore went through; [entitled] whether it found the entitlement.
  @protected
  void restored({required bool entitled});

  @override
  Future<void> load() async {
    await super.load();
    if (isClosed) return;
    if (state.status == PaywallStatus.ready && !_viewed && !_isEntitled()) {
      _viewed = true;
      viewed(_offering.id);
    }
  }

  @override
  Future<void> purchase() async {
    final plan = state.selected;
    await super.purchase();
    // An ignored call (busy, nothing loaded) leaves no purchased outcome.
    if (plan != null && state.outcome == PaywallOutcome.purchased) {
      purchased(plan);
    }
  }

  @override
  Future<void> restore() async {
    await super.restore();
    switch (state.outcome) {
      case PaywallOutcome.restored:
        restored(entitled: true);
      case PaywallOutcome.nothingToRestore:
        restored(entitled: false);
      case _:
    }
  }
}

/// [GetOffering] keeping the id of the offering it last loaded, which the
/// paywall's state does not carry.
class _KeptOffering implements GetOffering {
  _KeptOffering(this._getOffering);

  final GetOffering _getOffering;
  String? id;

  @override
  Future<Result<Offering>> call([NoParams params = const NoParams()]) async {
    final result = await _getOffering(params);
    id = result.valueOrNull?.id;
    return result;
  }
}
