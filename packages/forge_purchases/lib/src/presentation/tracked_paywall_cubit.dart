import 'package:flutter/foundation.dart';
import 'package:forge_core/forge_core.dart';

import '../domain/paywall_moment.dart';
import '../domain/purchases_models.dart';
import '../domain/purchases_usecases.dart';
import 'paywall_cubit.dart';

/// A [PaywallCubit] that tells the app what happened on it, e.g. for
/// analytics: [viewed] once the plans first show to a user not entitled
/// ([isEntitled] false; an entitled user's paywall closes at once), then
/// [purchased], [purchaseMissed], [restored], [restoreFailed] and
/// [offeringFailed]. The page calls [entitlementActivated] when the
/// entitlement turns active while it is open, so a pending purchase
/// approved meanwhile is reported as [purchased]. Where [offeringDecides],
/// the offering's metadata says whether it may be closed ([closable]).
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

  /// The plan of the last purchase left pending, until it is reported.
  Plan? _pending;

  /// Whether the user can close the paywall. Always, but where the
  /// offering decides, as its metadata says ([offeringDismissible]): not
  /// until it is known, and always when it could not be loaded.
  bool get closable =>
      !_offeringDecides ||
      state.status == PaywallStatus.loadFailed ||
      state.status != PaywallStatus.loading &&
          offeringDismissible(state.metadata);

  /// The plans showed for the first time to a user not entitled;
  /// [offeringId] is the shown [Offering.id]. [state] then holds the
  /// shown offering's plans and [PaywallState.metadata].
  @protected
  void viewed(String? offeringId);

  /// [plan] was bought and its entitlement is active, also when a purchase
  /// left pending here is approved later ([entitlementActivated]).
  @protected
  void purchased(Plan plan);

  /// A purchase of [plan] ended without the entitlement, for [reason]. A
  /// [PurchaseMiss.pending] one may still be [purchased] later.
  @protected
  void purchaseMissed(Plan plan, PurchaseMiss reason) {}

  /// The offering could not be loaded, for [failure]; on every load that
  /// fails, a retry's included.
  @protected
  void offeringFailed(Failure failure) {}

  /// A restore went through; [entitled] whether it found the entitlement.
  @protected
  void restored({required bool entitled});

  /// A restore failed, for [failure]; one the user cancelled is not.
  @protected
  void restoreFailed(Failure failure) {}

  /// The entitlement turned active while the paywall is open, as
  /// `EntitlementCubit` tells the page. If the last purchase here was left
  /// pending, it was approved: reports [purchased] for its plan, once.
  /// Does nothing when no purchase is pending, or while a purchase or
  /// restore runs, which reports itself.
  void entitlementActivated() {
    final plan = _pending;
    if (plan == null || state.isBusy || isClosed) return;
    _pending = null;
    purchased(plan);
  }

  @override
  Future<void> load() async {
    await super.load();
    if (isClosed) return;
    if (state.loadFailure case final failure?) {
      offeringFailed(failure);
    } else if (state.status == PaywallStatus.ready &&
        !_viewed &&
        !_isEntitled()) {
      _viewed = true;
      viewed(_offering.id);
    }
  }

  @override
  Future<void> purchase() async {
    final plan = state.selected;
    final ready = state.status == PaywallStatus.ready;
    await super.purchase();
    // An ignored call (busy, nothing loaded) leaves no outcome of its own.
    if (plan == null || !ready || isClosed) return;
    final outcome = state.outcome;
    if (outcome == PaywallOutcome.purchased) {
      _pending = null;
      purchased(plan);
      return;
    }
    if (outcome == PaywallOutcome.pending) _pending = plan;
    if (PurchaseMiss._of(outcome, state.failure) case final reason?) {
      purchaseMissed(plan, reason);
    }
  }

  @override
  Future<void> restore() async {
    final status = state.status;
    await super.restore();
    if (isClosed ||
        status != PaywallStatus.ready && status != PaywallStatus.loadFailed) {
      return;
    }
    switch (state.outcome) {
      case PaywallOutcome.restored:
        // The entitlement is the restored one, not a pending purchase's.
        _pending = null;
        restored(entitled: true);
      case PaywallOutcome.nothingToRestore:
        restored(entitled: false);
      case PaywallOutcome.failed:
        restoreFailed(state.failure ?? const UnknownFailure());
      case _:
    }
  }
}

/// Why a purchase on a [TrackedPaywallCubit] ended without the
/// entitlement, with a stable snake_case [code], e.g. for analytics.
enum PurchaseMiss {
  /// The user closed the store sheet.
  cancelled('cancelled'),

  /// Awaiting approval (Ask to Buy, a pending payment).
  pending('pending'),

  /// The store charged, but the entitlement is not active
  /// ([PaywallOutcome.notEntitled]).
  notEntitled('not_entitled'),

  /// [PurchaseFailureReason.storeUnavailable].
  storeUnavailable('store_unavailable'),

  /// [PurchaseFailureReason.productNotAvailable].
  productNotAvailable('product_not_available'),

  /// [PurchaseFailureReason.alreadyOwned].
  alreadyOwned('already_owned'),

  /// A failure that is no [PurchaseFailure], a network one included.
  other('other');

  const PurchaseMiss(this.code);

  final String code;

  /// Null for an outcome that is no miss.
  static PurchaseMiss? _of(PaywallOutcome? outcome, Failure? failure) =>
      switch (outcome) {
        PaywallOutcome.cancelled => cancelled,
        PaywallOutcome.pending => pending,
        PaywallOutcome.notEntitled => notEntitled,
        PaywallOutcome.failed => switch (failure) {
          PurchaseFailure(:final reason) => switch (reason) {
            PurchaseFailureReason.cancelled => cancelled,
            PurchaseFailureReason.pending => pending,
            PurchaseFailureReason.storeUnavailable => storeUnavailable,
            PurchaseFailureReason.productNotAvailable => productNotAvailable,
            PurchaseFailureReason.alreadyOwned => alreadyOwned,
          },
          _ => other,
        },
        PaywallOutcome.purchased ||
        PaywallOutcome.restored ||
        PaywallOutcome.nothingToRestore ||
        null => null,
      };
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
