import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../domain/purchases_usecases.dart';
import 'entitlement_cubit.dart';

/// Keeps a user without the entitlement out of the app while the current
/// offering is hard ([GetOfferingHard]): the paywall [show]s on every app
/// open (creation, and [appOpened]), whenever the entitlement turns
/// inactive (it lapsed, another user) and whenever the paywall was taken
/// away without the entitlement, until the user has it.
///
/// It checks ([check]) when created, on every [navigation] change (after
/// the frame) and when the app calls it, and shows only while [mayShow]
/// (e.g. past the app's start, no other paywall open). [show] opens the
/// paywall and completes once it closed, or gives null while it cannot open
/// yet. Unknown never blocks: an unknown entitlement waits for its answer,
/// and an offering that cannot be loaded lets the user in until the next
/// open.
class HardPaywallGate {
  HardPaywallGate({
    required this._navigation,
    required this._entitlement,
    required this._offeringHard,
    required this._mayShow,
    required this._show,
  }) {
    _navigation.addListener(_navigated);
    _entitlements = _entitlement.stream.listen((state) {
      if (state is EntitlementInactive) appOpened();
    });
    check();
  }

  final Listenable _navigation;
  final EntitlementCubit _entitlement;
  final GetOfferingHard _offeringHard;
  final bool Function() _mayShow;
  final Future<void>? Function() _show;
  late final StreamSubscription<EntitlementState> _entitlements;

  /// Whether the paywall is to be checked for: from creation until it is
  /// shown or found not needed.
  bool _due = true;
  bool _checking = false;
  bool _cancelled = false;

  /// The app came back from the background.
  void appOpened() {
    _due = true;
    check();
  }

  /// Shows the paywall now if it is due and may show.
  void check() => unawaited(_check());

  /// After the frame: never from inside the navigation's notification, and
  /// once a closed paywall has let go of whatever [_mayShow] reads.
  void _navigated() => SchedulerBinding.instance
    ..addPostFrameCallback((_) => check())
    ..ensureVisualUpdate();

  Future<void> _check() async {
    if (_cancelled || !_due || _checking || !_mayShow()) return;
    switch (_entitlement.state) {
      case EntitlementUnknown():
        return;
      case EntitlementActive():
        _due = false;
        return;
      case EntitlementInactive():
        break;
    }
    _checking = true;
    final hard = await _offeringHard();
    _checking = false;
    if (_cancelled) return;
    if (hard.valueOrNull != true) {
      _due = false;
      return;
    }
    // Things moved while the offering loaded: still due, for the next
    // change to check again.
    if (_entitlement.state is! EntitlementInactive || !_mayShow()) return;
    _due = false;
    final shown = _show();
    if (shown == null) {
      _due = true;
      return;
    }
    await shown;
    // Closed with the entitlement, or taken away without (navigation, a
    // failed load that let it close): checked again.
    if (!_cancelled) appOpened();
  }

  Future<void> cancel() async {
    _cancelled = true;
    _navigation.removeListener(_navigated);
    await _entitlements.cancel();
  }
}
