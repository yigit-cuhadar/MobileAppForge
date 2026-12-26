import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:forge_core/forge_core.dart';

import '../domain/purchases_models.dart';
import '../domain/purchases_usecases.dart';

sealed class EntitlementState extends Equatable {
  const EntitlementState();

  @override
  List<Object?> get props => [];
}

/// Not resolved: before the first [EntitlementCubit.identify] or
/// [EntitlementCubit.reset] completes, while switching users, and after a
/// failed identify. Do not gate on it.
final class EntitlementUnknown extends EntitlementState {
  const EntitlementUnknown();
}

final class EntitlementInactive extends EntitlementState {
  const EntitlementInactive();
}

final class EntitlementActive extends EntitlementState {
  const EntitlementActive(this.entitlement);
  final Entitlement entitlement;

  @override
  List<Object?> get props => [entitlement];
}

/// App-wide entitlement state. Registered as a singleton; configures the
/// store on creation. The app calls [identify] or [reset] at startup and on
/// every session change, so purchases follow its account.
///
/// An entitlement counts until the store answers otherwise: one that ran
/// out while the store cannot be reached stays [EntitlementActive], and the
/// store is asked again. After a relaunch the store's own cache decides:
/// RevenueCat's lets it count up to three days after its last answer, but
/// a failed check at expiry has dropped it, and the state is then unknown.
class EntitlementCubit extends Cubit<EntitlementState> {
  EntitlementCubit({
    required ConfigurePurchases configure,
    required WatchEntitlement watchEntitlement,
    required this._identify,
    required this._reset,
    required this._refresh,
    required this._getManagementUrl,
    required this._presentCustomerCenter,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       super(const EntitlementUnknown()) {
    _subscription = watchEntitlement().listen(_onEntitlement);
    _queue = configure();
  }

  final IdentifyPurchaser _identify;
  final ResetPurchaser _reset;
  final RefreshEntitlement _refresh;
  final GetManagementUrl _getManagementUrl;
  final PresentCustomerCenter _presentCustomerCenter;
  final DateTime Function() _clock;
  late final StreamSubscription<Entitlement> _subscription;
  Timer? _expiryTimer;

  /// Set while the entitlement ran out and the store has not answered since.
  AppLifecycleListener? _expiryUnanswered;

  /// The first wait after a failed check at expiry, doubled each time, and
  /// how many times it is tried again before only a resume does.
  static const _retryDelay = Duration(minutes: 1);
  static const _retries = 5;

  /// Configure, then user switches, one at a time and in call order.
  late Future<void> _queue;

  /// Whether the store is on [_userId]; until then, stream values may
  /// belong to another user and are ignored.
  bool _resolved = false;
  String? _userId;

  bool get isActive => state is EntitlementActive;

  /// A failure leaves the state unknown; call again to retry.
  Future<Result<void>> identify(String userId) =>
      _switchUser(userId, () => _identify(userId), const EntitlementUnknown());

  /// A failure leaves the state inactive: a signed-out user is not entitled.
  Future<Result<void>> reset() =>
      _switchUser(null, _reset.call, const EntitlementInactive());

  /// The platform's manage-subscription page, for the app to open.
  Future<Result<Uri>> managementUrl() => _getManagementUrl();

  /// The store setup's subscription management (RevenueCat's Customer
  /// Center), completing when it closes; false, showing nothing, where
  /// there is none: open [managementUrl] then.
  Future<Result<bool>> presentCustomerCenter() => _presentCustomerCenter();

  Future<Result<void>> _switchUser(
    String? userId,
    Future<Result<Entitlement>> Function() action,
    EntitlementState onFailure,
  ) {
    final run = _queue.then<Result<void>>((_) async {
      if (_resolved && userId == _userId) return const Ok(null);
      _resolved = false;
      _userId = userId;
      _endExpiryCheck();
      if (!isClosed && state is! EntitlementUnknown) {
        emit(const EntitlementUnknown());
      }
      final result = await action();
      if (isClosed) return result;
      result.fold((entitlement) {
        _resolved = true;
        _show(entitlement);
      }, (_) => emit(onFailure));
      return result;
    });
    _queue = run;
    return run;
  }

  void _onEntitlement(Entitlement entitlement) {
    if (_resolved) _show(entitlement);
  }

  void _show(Entitlement entitlement) {
    emit(
      entitlement.isActive
          ? EntitlementActive(entitlement)
          : const EntitlementInactive(),
    );
    // Stores do not notify when a period simply runs out; check again then.
    _endExpiryCheck();
    final expiresAt = entitlement.expiresAt;
    if (!entitlement.isActive || expiresAt == null) return;
    final wait = expiresAt.difference(_clock());
    if (wait > Duration.zero) _expiryTimer = Timer(wait, _checkExpiry);
  }

  /// Asks the store what came of the entitlement that ran out; its answer
  /// comes through the stream.
  Future<void> _checkExpiry([int retry = 0]) async {
    _expiryTimer?.cancel();
    final checked = state;
    final result = await _refresh();
    if (isClosed || result.isOk || state != checked) return;
    // Only after a failure: a refresh drops the store's cached answer, which
    // an offline user still needs at the next launch.
    _expiryUnanswered ??= AppLifecycleListener(onResume: _checkExpiry);
    _expiryTimer?.cancel();
    if (retry == _retries) return;
    _expiryTimer = Timer(
      _retryDelay * (1 << retry),
      () => _checkExpiry(retry + 1),
    );
  }

  void _endExpiryCheck() {
    _expiryTimer?.cancel();
    _expiryUnanswered?.dispose();
    _expiryUnanswered = null;
  }

  @override
  Future<void> close() async {
    _endExpiryCheck();
    await _subscription.cancel();
    return super.close();
  }
}
