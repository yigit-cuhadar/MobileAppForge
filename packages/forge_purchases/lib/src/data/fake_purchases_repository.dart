import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:forge_core/forge_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/purchases_models.dart';
import '../domain/purchases_repository.dart';
import 'entitlement_channel.dart';

/// In-memory store for development and demos before any store account
/// exists. Simulates one device with one store account: its subscription
/// belongs to the user who bought or last restored it (buying it again as
/// another user transfers it, like RevenueCat's default), a user is offered
/// trials until their first subscription, as on the App Store, plans' win-back
/// offers once their subscription has ended (instead of any trial), and
/// renewals and expiry follow the clock. With [preferences] the store
/// account and the last user are kept on the device, so they survive a
/// relaunch as a real store's do (an uninstall clears them); without, they
/// live for the process.
class FakePurchasesRepository implements PurchasesRepository {
  /// [cachedUserId] is the user the SDK would resume on a cold start when
  /// none is kept.
  FakePurchasesRepository({
    required this._plans,
    this.purchaseDelay = const Duration(seconds: 1),
    this._cachedUserId,
    this._preferences,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final List<Plan> _plans;
  final String? _cachedUserId;
  final SharedPreferencesAsync? _preferences;
  final DateTime Function() _clock;

  static const _keptKey = 'forge_purchases.fakeStore';

  /// How long the simulated store sheet takes.
  final Duration purchaseDelay;

  /// Returned by [offering], [purchase] and [restore] until cleared, e.g.
  /// `PurchaseFailure(PurchaseFailureReason.cancelled)` or `NetworkFailure()`.
  /// A pending purchase completes with [approvePending].
  Failure? failure;

  /// Returned by [configure], [identify] and [reset] until cleared.
  Failure? sessionFailure;

  /// The offering's metadata, as a store setup would give it.
  Map<String, Object?> metadata = const {};

  final _channel = EntitlementChannel();
  var _anonymousCount = 0;
  String? _user;
  _Subscription? _subscription;
  final _trialUsers = <String>{};
  ({Plan plan, String owner})? _pending;

  @override
  Future<Result<void>> configure() => guard(() async {
    _throw(sessionFailure);
    if (_user == null) await _load();
    _user ??= _cachedUserId ?? _newAnonymousUser();
  });

  @override
  Future<Result<Entitlement>> identify(String userId) =>
      _switchUser(() => userId);

  @override
  Future<Result<Entitlement>> reset() => _switchUser(
    () => _user!.startsWith(_anonymousPrefix) ? _user! : _newAnonymousUser(),
  );

  @override
  Stream<Entitlement> watchEntitlement() => _channel.stream;

  @override
  Future<Result<Entitlement>> refresh() async => Ok(_publish());

  @override
  Future<Result<Offering>> offering() => guard(() async {
    _throw(failure);
    if (_plans.isEmpty) {
      throw const PurchaseFailure(PurchaseFailureReason.productNotAvailable);
    }
    final lapsed = _lapsed;
    final eligible = !_trialUsers.contains(_user);
    return Offering([
      for (final plan in _plans)
        lapsed && plan.winBack != null
            ? _withoutOffers(plan, winBack: plan.winBack)
            : eligible
            ? _withoutOffers(plan, trial: plan.trial, intro: plan.intro)
            : _withoutOffers(plan),
    ], metadata: metadata);
  });

  /// No ad network: the fake's [metadata] stands in for targeting.
  @override
  Future<Result<bool>> recordAdAttribution({required bool lookUp}) async =>
      const Ok(false);

  /// Counts them in [paywallImpressions], as no store setup does.
  @override
  Future<Result<void>> trackPaywallImpression() async {
    paywallImpressions++;
    return const Ok(null);
  }

  /// How many paywall showings were recorded.
  var paywallImpressions = 0;

  @override
  Future<Result<Entitlement>> purchase(Plan plan) => guard(() async {
    await Future<void>.delayed(purchaseDelay);
    final failure = this.failure;
    if (failure is PurchaseFailure &&
        failure.reason == PurchaseFailureReason.pending) {
      _pending = (plan: plan, owner: _user!);
    }
    _throw(failure);
    final current = _subscription;
    if (current != null && current.plan.id == plan.id && current.isActive) {
      if (current.owner == _user) {
        throw const PurchaseFailure(PurchaseFailureReason.alreadyOwned);
      }
      current.owner = _user!;
      return _publish();
    }
    _start(plan, _user!, winBack: plan.winBack != null && _lapsed);
    return _publish();
  });

  @override
  Future<Result<Entitlement>> restore() => guard(() async {
    await Future<void>.delayed(purchaseDelay);
    _throw(failure);
    _subscription?.owner = _user!;
    return _publish();
  });

  @override
  Future<Result<Uri>> managementUrl() async => Ok(storeSubscriptionsUrl());

  /// The fake has no Customer Center, set up or not.
  @override
  Future<Result<bool>> presentCustomerCenter() async => const Ok(false);

  /// Completes the last pending purchase, as an approved Ask to Buy would.
  void approvePending() {
    final pending = _pending;
    if (pending == null) return;
    _pending = null;
    _start(pending.plan, pending.owner);
    _publish();
  }

  /// Simulates the user turning off auto-renew in the store settings.
  void cancelRenewal() {
    _subscription?.willRenew = false;
    _publish();
  }

  /// Simulates the subscription running out now, as if auto-renew had been
  /// off; its owner is then offered the plans' win-back offers.
  void lapse() {
    _subscription?.lapse();
    _publish();
  }

  /// Whether the current user's subscription has ended.
  bool get _lapsed {
    final subscription = _subscription;
    return subscription != null &&
        subscription.owner == _user &&
        !subscription.isActive;
  }

  static const _anonymousPrefix = r'$anonymous:';

  String _newAnonymousUser() => '$_anonymousPrefix${_anonymousCount++}';

  Future<Result<Entitlement>> _switchUser(String Function() nextUser) {
    _channel.close();
    return guard(() async {
      _throw(sessionFailure);
      _user = nextUser();
      _keep();
      return _channel.open(_entitlement());
    });
  }

  /// With [winBack] the configured plan's free win-back period replaces the
  /// trial.
  void _start(Plan plan, String owner, {bool winBack = false}) {
    final configured = _plans.firstWhere(
      (p) => p.id == plan.id,
      orElse: () => throw const PurchaseFailure(
        PurchaseFailureReason.productNotAvailable,
      ),
    );
    final firstTime = _trialUsers.add(owner);
    final trial = winBack
        ? configured.winBack?.free
        : firstTime
        ? configured.trial
        : null;
    _subscription = _Subscription(
      plan: configured,
      owner: owner,
      start: _clock(),
      trial: trial,
      clock: _clock,
    );
  }

  Entitlement _publish() {
    _keep();
    return _channel.add(_entitlement());
  }

  /// Writes the state as it is when the write's turn comes, one at a time.
  Future<void> _kept = Future.value();

  void _keep() {
    final preferences = _preferences;
    if (preferences == null) return;
    _kept = _kept.then((_) async {
      try {
        await preferences.setString(_keptKey, jsonEncode(_toJson()));
      } catch (error, stack) {
        Log.e('purchases', 'Fake store not kept', error, stack);
      }
    });
  }

  Map<String, Object?> _toJson() => {
    'user': _user,
    'anonymousCount': _anonymousCount,
    'trialUsers': _trialUsers.toList(),
    'subscription': _subscription?.toJson(),
  };

  /// The kept state; a subscription to a plan no longer offered is
  /// dropped. An unreadable one starts the store afresh.
  Future<void> _load() async {
    final preferences = _preferences;
    if (preferences == null) return;
    try {
      final kept = await preferences.getString(_keptKey);
      if (kept == null) return;
      final json = jsonDecode(kept) as Map<String, Object?>;
      _user = json['user'] as String?;
      _anonymousCount = json['anonymousCount'] as int;
      _trialUsers.addAll((json['trialUsers'] as List).cast<String>());
      if (json['subscription'] case final Map<String, Object?> subscription) {
        final plan = _plans
            .where((p) => p.id == subscription['plan'])
            .firstOrNull;
        if (plan != null) {
          _subscription = _Subscription.fromJson(subscription, plan, _clock);
        }
      }
    } catch (error, stack) {
      Log.e('purchases', 'Kept fake store unreadable', error, stack);
    }
  }

  Entitlement _entitlement() {
    final subscription = _subscription;
    return subscription == null || subscription.owner != _user
        ? const Entitlement.none()
        : subscription.toEntitlement();
  }
}

void _throw(Failure? failure) {
  if (failure != null) throw failure;
}

/// [plan] with only the offers given.
Plan _withoutOffers(
  Plan plan, {
  OfferPeriod? trial,
  IntroOffer? intro,
  WinBackOffer? winBack,
}) => Plan(
  id: plan.id,
  period: plan.period,
  price: plan.price,
  priceAmount: plan.priceAmount,
  currencyCode: plan.currencyCode,
  trial: trial,
  intro: intro,
  winBack: winBack,
);

class _Subscription {
  _Subscription({
    required this.plan,
    required this.owner,
    required DateTime start,
    required OfferPeriod? trial,
    required this._clock,
  }) : _start = start,
       _trial = trial,
       _trialEnd = trial == null ? null : _add(start, trial),
       _paidStart = trial == null ? start : _add(start, trial),
       _paidPeriods = trial == null ? 1 : 0;

  factory _Subscription.fromJson(
    Map<String, Object?> json,
    Plan plan,
    DateTime Function() clock,
  ) {
    final trial = json['trial'] as Map<String, Object?>?;
    final lapsedAt = json['lapsedAt'] as String?;
    return _Subscription(
        plan: plan,
        owner: json['owner']! as String,
        start: DateTime.parse(json['start']! as String),
        trial: trial == null
            ? null
            : OfferPeriod(
                trial['count']! as int,
                PeriodUnit.values.byName(trial['unit']! as String),
              ),
        clock: clock,
      )
      ..willRenew = json['willRenew']! as bool
      .._paidPeriods = json['paidPeriods']! as int
      .._lapsedAt = lapsedAt == null ? null : DateTime.parse(lapsedAt);
  }

  final Plan plan;
  String owner;
  bool willRenew = true;
  final DateTime _start;
  final OfferPeriod? _trial;

  Map<String, Object?> toJson() => {
    'plan': plan.id,
    'owner': owner,
    'start': _start.toIso8601String(),
    'trial': switch (_trial) {
      null => null,
      final trial => {'count': trial.count, 'unit': trial.unit.name},
    },
    'paidPeriods': _paidPeriods,
    'willRenew': willRenew,
    'lapsedAt': _lapsedAt?.toIso8601String(),
  };

  /// When [lapse] ended it early.
  DateTime? _lapsedAt;
  final DateTime Function() _clock;
  final DateTime? _trialEnd;

  /// Renewals count from here, so a subscription bought on the 31st renews
  /// on the last day of shorter months and on the 31st again after them.
  final DateTime _paidStart;

  /// Paid periods begun; 0 during the trial.
  int _paidPeriods;

  bool get _isLifetime => plan.period == PlanPeriod.lifetime;

  DateTime get _currentEnd => _paidPeriods == 0
      ? _trialEnd!
      : _addMonths(
          _paidStart,
          _paidPeriods * (plan.period == PlanPeriod.yearly ? 12 : 1),
        );

  /// Null for lifetime. Renews every period that has passed.
  DateTime? get periodEnd {
    if (_isLifetime) return null;
    if (_lapsedAt case final lapsedAt?) return lapsedAt;
    while (willRenew && !_clock().isBefore(_currentEnd)) {
      _paidPeriods++;
    }
    return _currentEnd;
  }

  void lapse() {
    if (_isLifetime) return;
    willRenew = false;
    _lapsedAt = _clock();
  }

  bool get isActive {
    final end = periodEnd;
    return end == null || _clock().isBefore(end);
  }

  Entitlement toEntitlement() {
    final end = periodEnd;
    final active = isActive;
    return Entitlement(
      isActive: active,
      productId: plan.id,
      expiresAt: end,
      willRenew: active && willRenew && !_isLifetime,
      isInTrial: !_isLifetime && _paidPeriods == 0,
      store: PurchaseStore.test,
    );
  }
}

DateTime _add(DateTime from, OfferPeriod period) => switch (period.unit) {
  PeriodUnit.day => from.add(Duration(days: period.count)),
  PeriodUnit.week => from.add(Duration(days: 7 * period.count)),
  PeriodUnit.month => _addMonths(from, period.count),
  PeriodUnit.year => _addMonths(from, 12 * period.count),
};

/// Clamps to the month's last day: Jan 31 + 1 month is Feb 28 (or 29).
DateTime _addMonths(DateTime from, int months) {
  final index = from.month - 1 + months;
  final year = from.year + index ~/ 12;
  final month = index % 12 + 1;
  final lastDay = DateTime.utc(year, month + 1, 0).day;
  return from.copyWith(year: year, month: month, day: min(from.day, lastDay));
}
