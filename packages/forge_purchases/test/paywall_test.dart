import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_purchases/forge_purchases.dart';

const monthly = Plan(
  id: 'pro_monthly',
  period: PlanPeriod.monthly,
  price: r'$4.99',
  priceAmount: 4.99,
  currencyCode: 'USD',
);
const yearly = Plan(
  id: 'pro_yearly',
  period: PlanPeriod.yearly,
  price: r'$39.99',
  priceAmount: 39.99,
  currencyCode: 'USD',
  trial: OfferPeriod(7, PeriodUnit.day),
);

FakePurchasesRepository fakeStore([
  List<Plan> plans = const [monthly, yearly],
]) => FakePurchasesRepository(plans: plans, purchaseDelay: Duration.zero);

EntitlementCubit entitlementOn(FakePurchasesRepository store) =>
    EntitlementCubit(
      configure: ConfigurePurchases(store),
      watchEntitlement: WatchEntitlement(store),
      identify: IdentifyPurchaser(store),
      reset: ResetPurchaser(store),
      refresh: RefreshEntitlement(store),
      getManagementUrl: GetManagementUrl(store),
      presentCustomerCenter: PresentCustomerCenter(store),
      // Past every expiry, so no expiry timer outlives a test.
      clock: () => DateTime(9999),
    );

void main() {
  test('paywallMomentDue: only for a user known not to be entitled who '
      'has known not to have had it', () {
    expect(paywallMomentDue(entitled: false, shown: false), isTrue);
    expect(paywallMomentDue(entitled: false, shown: true), isFalse);
    expect(paywallMomentDue(entitled: false, shown: null), isFalse);
    expect(paywallMomentDue(entitled: true, shown: false), isFalse);
    expect(paywallMomentDue(entitled: null, shown: false), isFalse);
  });

  test('paywallDueEvery: the 1st and every nth after; never unknown', () {
    expect(
      [for (var count = 1; count <= 8; count++) paywallDueEvery(count, 3)],
      [true, false, false, true, false, false, true, false],
    );
    expect(paywallDueEvery(null, 3), isFalse);
  });

  test('offeringDismissible is true unless the metadata says false', () {
    expect(offeringDismissible(const {}), isTrue);
    expect(offeringDismissible(const {dismissibleKey: true}), isTrue);
    expect(offeringDismissible(const {dismissibleKey: 'true'}), isTrue);
    expect(offeringDismissible(const {dismissibleKey: null}), isTrue);
    expect(offeringDismissible(const {'other': false}), isTrue);
    expect(offeringDismissible(const {dismissibleKey: false}), isFalse);
    expect(offeringDismissible(const {dismissibleKey: 'false'}), isFalse);
  });

  group('GetOfferingHard', () {
    test('is true only when the metadata says not dismissible', () async {
      final store = fakeStore();
      final hard = GetOfferingHard(GetOffering(store));

      expect((await hard()).valueOrNull, isFalse);
      store.metadata = const {dismissibleKey: false};
      expect((await hard()).valueOrNull, isTrue);
      store.metadata = const {dismissibleKey: 'false'};
      expect((await hard()).valueOrNull, isTrue);
    });

    test('passes a failure through', () async {
      final store = fakeStore()
        ..metadata = const {dismissibleKey: false}
        ..failure = const NetworkFailure();

      expect((await GetOfferingHard(GetOffering(store))()).isOk, isFalse);
    });
  });

  group('GetTrial', () {
    test("is the first trial in the offering's order", () async {
      const monthlyTrial = Plan(
        id: 'pro_monthly',
        period: PlanPeriod.monthly,
        price: r'$4.99',
        priceAmount: 4.99,
        currencyCode: 'USD',
        trial: OfferPeriod(3, PeriodUnit.day),
      );
      final first = await GetTrial(
        GetOffering(fakeStore([yearly, monthlyTrial])),
      )();
      final firstMonthly = await GetTrial(
        GetOffering(fakeStore([monthlyTrial, yearly])),
      )();

      expect(first.valueOrNull, const OfferPeriod(7, PeriodUnit.day));
      expect(firstMonthly.valueOrNull, const OfferPeriod(3, PeriodUnit.day));
    });

    test('is null when no plan has one', () async {
      final trial = await GetTrial(GetOffering(fakeStore([monthly])))();

      expect(trial.isOk, isTrue);
      expect(trial.valueOrNull, isNull);
    });

    test('passes a failure through', () async {
      final trial = await GetTrial(GetOffering(fakeStore(const [])))();

      expect(trial.isOk, isFalse);
    });
  });

  group('GetPaywallLayout', () {
    late String code;

    setUp(() => code = paywallLayoutDefault);

    test('is the cards until the server sends a layout', () {
      expect(GetPaywallLayout(() => code)(), PaywallLayout.cards);
    });

    test("maps the server's code; anything else is the cards", () {
      for (final (value, layout) in [
        ('a', PaywallLayout.list),
        ('b', PaywallLayout.cards),
        ('', PaywallLayout.cards),
        ('c', PaywallLayout.single),
        ('d', PaywallLayout.cards),
        ('A', PaywallLayout.cards),
      ]) {
        code = value;
        expect(GetPaywallLayout(() => code)(), layout, reason: value);
      }
    });

    test('reads the code on every call; an override wins until '
        'cleared', () {
      code = 'b';
      final override = PaywallLayoutOverride()..layout = PaywallLayout.list;
      final getLayout = GetPaywallLayout(() => code, override: override);

      expect(getLayout(), PaywallLayout.list);
      override.layout = null;
      expect(getLayout(), PaywallLayout.cards);
      code = 'c';
      expect(getLayout(), PaywallLayout.single);
    });
  });

  group('TrialCubit', () {
    TrialCubit cubitOn(List<Plan> plans) =>
        TrialCubit(GetTrial(GetOffering(fakeStore(plans))));

    test('knows no trial before it loads', () {
      expect(cubitOn(const [yearly]).state, isNull);
    });

    blocTest<TrialCubit, OfferPeriod?>(
      "loads the store's trial",
      build: () => cubitOn(const [monthly, yearly]),
      act: (cubit) => cubit.load(),
      expect: () => [const OfferPeriod(7, PeriodUnit.day)],
    );

    blocTest<TrialCubit, OfferPeriod?>(
      'stays without a trial when the store has none to offer',
      build: () => cubitOn(const []),
      act: (cubit) => cubit.load(),
      expect: () => <OfferPeriod?>[],
    );
  });

  group('TrackedPaywallCubit', () {
    late FakePurchasesRepository store;
    late bool entitled;

    setUp(() => entitled = false);

    _Tracked build({
      List<Plan> plans = const [monthly, yearly],
      bool offeringDecides = false,
      GetOffering? getOffering,
      PurchasePlan? purchasePlan,
    }) {
      store = fakeStore(plans);
      return _Tracked(
        getOffering: getOffering ?? GetOffering(store),
        purchasePlan: purchasePlan ?? PurchasePlan(store),
        restorePurchases: RestorePurchases(store),
        isEntitled: () => entitled,
        offeringDecides: offeringDecides,
      );
    }

    test('reports one view with the offering id, however often it '
        'loads', () async {
      final cubit = build(getOffering: _NamedOffering());
      await cubit.load();
      await cubit.load();

      expect(cubit.events, ['viewed default']);
      await cubit.close();
    });

    test('reports no view for a failed load or an entitled user', () async {
      final failed = build(plans: const []);
      await failed.load();
      entitled = true;
      final subscriber = build();
      await subscriber.load();

      expect(failed.state.status, PaywallStatus.loadFailed);
      expect(subscriber.state.status, PaywallStatus.ready);
      expect(failed.events, ['offering failed PurchaseFailure']);
      expect(subscriber.events, isEmpty);
      await failed.close();
      await subscriber.close();
    });

    test('reports a purchase with its plan', () async {
      final cubit = build();
      await store.configure();
      await cubit.load();
      await cubit.purchase();

      expect(cubit.state.outcome, PaywallOutcome.purchased);
      expect(cubit.events, ['viewed null', 'purchased pro_monthly']);
      await cubit.close();
    });

    test('the view sees the shown offering in its state', () async {
      final cubit = build();
      store.metadata = const {'variant': 'b'};
      await cubit.load();

      expect(cubit.metadataAtView, {'variant': 'b'});
      await cubit.close();
    });

    test('reports each purchase that does not go through, with its plan '
        'and why', () async {
      final cubit = build();
      await store.configure();
      // Ignored: nothing loaded.
      await cubit.purchase();
      await cubit.load();
      for (final failure in const [
        PurchaseFailure(PurchaseFailureReason.cancelled),
        PurchaseFailure(PurchaseFailureReason.pending),
        PurchaseFailure(PurchaseFailureReason.storeUnavailable),
        PurchaseFailure(PurchaseFailureReason.productNotAvailable),
        PurchaseFailure(PurchaseFailureReason.alreadyOwned),
        NetworkFailure(),
        UnknownFailure(),
      ]) {
        store.failure = failure;
        await cubit.purchase();
      }

      expect(cubit.events, [
        'viewed null',
        for (final code in [
          'cancelled',
          'pending',
          'store_unavailable',
          'product_not_available',
          'already_owned',
          'other',
          'other',
        ])
          'missed pro_monthly $code',
      ]);
      await cubit.close();
    });

    test('reports a purchase charged without the entitlement as not '
        'entitled', () async {
      final cubit = build(purchasePlan: _NotEntitled());
      await cubit.load();
      cubit.select(yearly);
      await cubit.purchase();

      expect(cubit.state.outcome, PaywallOutcome.notEntitled);
      expect(cubit.events, ['viewed null', 'missed pro_yearly not_entitled']);
      await cubit.close();
    });

    test('reports every offering that could not be loaded', () async {
      final cubit = build(plans: const []);
      await cubit.load();
      await cubit.load();

      expect(cubit.events, [
        'offering failed PurchaseFailure',
        'offering failed PurchaseFailure',
      ]);
      await cubit.close();
    });

    test('reports a restore with whether it found the entitlement, and one '
        'that failed', () async {
      final cubit = build();
      await store.configure();
      await cubit.load();
      await cubit.restore();
      await store.purchase(monthly);
      await cubit.restore();
      store.failure = const NetworkFailure();
      await cubit.restore();
      store.failure = const PurchaseFailure(PurchaseFailureReason.cancelled);
      await cubit.restore();

      expect(cubit.events, [
        'viewed null',
        'restored false',
        'restored true',
        'restore failed NetworkFailure',
      ]);
      await cubit.close();
    });

    test('a pending purchase approved while open is reported as bought, '
        'once', () async {
      final cubit = build();
      await store.configure();
      await cubit.load();
      cubit.select(yearly);
      store.failure = const PurchaseFailure(PurchaseFailureReason.pending);
      await cubit.purchase();
      store.failure = null;
      store.approvePending();
      cubit
        ..entitlementActivated()
        ..entitlementActivated();

      expect(cubit.events, [
        'viewed null',
        'missed pro_yearly pending',
        'purchased pro_yearly',
      ]);
      await cubit.close();
    });

    test('the entitlement turning active without a pending purchase reports '
        'nothing', () async {
      final cubit = build();
      await store.configure();
      await cubit.load();
      cubit.entitlementActivated();
      await cubit.purchase();
      cubit.entitlementActivated();

      expect(cubit.events, ['viewed null', 'purchased pro_monthly']);
      await cubit.close();
    });

    test('a pending purchase is not reported while another purchase '
        'runs', () async {
      final purchase = _HeldPurchase();
      final cubit = build(purchasePlan: purchase);
      await cubit.load();
      purchase.next = const Err(PurchaseFailure(PurchaseFailureReason.pending));
      await cubit.purchase();
      final running = cubit.purchase();
      cubit.entitlementActivated();
      purchase.complete(const Ok(Entitlement(isActive: true)));
      await running;
      cubit.entitlementActivated();

      expect(cubit.events, [
        'viewed null',
        'missed pro_monthly pending',
        'purchased pro_monthly',
      ]);
      await cubit.close();
    });

    test('is always closable where the offering does not decide', () async {
      final cubit = build();
      store.metadata = const {dismissibleKey: false};
      expect(cubit.closable, isTrue);
      await cubit.load();
      expect(cubit.closable, isTrue);
      await cubit.close();
    });

    test('where the offering decides: not while loading, then as the '
        'offering says', () async {
      final cubit = build(offeringDecides: true);
      expect(cubit.closable, isFalse);
      await cubit.load();
      expect(cubit.closable, isTrue);

      store.metadata = const {dismissibleKey: false};
      await cubit.load();
      expect(cubit.closable, isFalse);
      await cubit.close();
    });

    test('where the offering decides, closable when it could not be '
        'loaded', () async {
      final cubit = build(plans: const [], offeringDecides: true);
      await cubit.load();

      expect(cubit.state.status, PaywallStatus.loadFailed);
      expect(cubit.closable, isTrue);
      await cubit.close();
    });
  });

  group('HardPaywallGate', () {
    late FakePurchasesRepository store;
    late EntitlementCubit entitlement;
    late ChangeNotifier navigation;
    late HardPaywallGate gate;
    late bool mayShow;
    late bool canOpen;
    late int offeringLoads;
    late List<Completer<void>> shown;

    setUp(() {
      store = fakeStore()..metadata = const {dismissibleKey: false};
      entitlement = entitlementOn(store);
      navigation = ChangeNotifier();
      mayShow = true;
      canOpen = true;
      offeringLoads = 0;
      shown = [];
    });

    tearDown(() async {
      await gate.cancel();
      await entitlement.close();
      navigation.dispose();
    });

    /// Paywalls shown and not closed.
    int open() => shown.where((paywall) => !paywall.isCompleted).length;

    void start() => gate = HardPaywallGate(
      navigation: navigation,
      entitlement: entitlement,
      offeringHard: GetOfferingHard(
        _CountingOffering(store, () => offeringLoads++),
      ),
      // While a paywall is open no other may show, as in an app.
      mayShow: () => mayShow && open() == 0,
      show: () {
        if (!canOpen) return null;
        final paywall = Completer<void>();
        shown.add(paywall);
        return paywall.future;
      },
    );

    Future<void> identify() async {
      await entitlement.identify('u1');
      await pumpEventQueue();
    }

    Future<void> close() async {
      shown.last.complete();
      await pumpEventQueue();
    }

    Future<void> buy() async {
      await store.purchase(monthly);
      await pumpEventQueue();
    }

    test('an unknown entitlement waits; inactive shows while the offering '
        'is hard', () async {
      start();
      await pumpEventQueue();
      expect(open(), 0);
      expect(offeringLoads, 0);

      await identify();
      expect(open(), 1);
    });

    test('the entitlement passes, also once bought on the paywall', () async {
      start();
      await identify();
      await buy();
      await close();
      expect(open(), 0);

      gate.appOpened();
      await pumpEventQueue();
      expect(shown, hasLength(1));
    });

    test('a soft offering passes, checked once per open', () async {
      store.metadata = const {};
      start();
      await identify();
      expect(open(), 0);
      expect(offeringLoads, 1);

      gate.check();
      await pumpEventQueue();
      expect(offeringLoads, 1);

      store.metadata = const {dismissibleKey: false};
      gate.appOpened();
      await pumpEventQueue();
      expect(open(), 1);
    });

    test('an offering that cannot be loaded lets the user in until the next '
        'open', () async {
      store.failure = const NetworkFailure();
      start();
      await identify();
      expect(open(), 0);

      store.failure = null;
      gate.appOpened();
      await pumpEventQueue();
      expect(open(), 1);
    });

    test('it waits while it may not show', () async {
      mayShow = false;
      start();
      await identify();
      expect(open(), 0);
      expect(offeringLoads, 0);

      mayShow = true;
      gate.check();
      await pumpEventQueue();
      expect(open(), 1);
    });

    test('a paywall that cannot open yet stays due', () async {
      canOpen = false;
      start();
      await identify();
      expect(open(), 0);

      canOpen = true;
      gate.check();
      await pumpEventQueue();
      expect(open(), 1);
    });

    test('closed without the entitlement, it shows again', () async {
      start();
      await identify();
      await close();

      expect(shown, hasLength(2));
      expect(open(), 1);
    });

    test('coming back with the paywall open shows no second one', () async {
      start();
      await identify();
      gate.appOpened();
      await pumpEventQueue();

      expect(shown, hasLength(1));
    });

    test('the entitlement running out blocks again', () async {
      start();
      await identify();
      await buy();
      await close();
      expect(open(), 0);

      store.lapse();
      await pumpEventQueue();
      expect(open(), 1);
    });

    test('a cancelled gate shows nothing more', () async {
      start();
      await gate.cancel();
      await identify();

      expect(open(), 0);
    });

    testWidgets('a navigation checks after the frame', (tester) async {
      mayShow = false;
      start();
      await tester.runAsync(identify);
      await tester.pump();
      expect(offeringLoads, 0);

      mayShow = true;
      navigation.notifyListeners();
      expect(offeringLoads, 0, reason: 'not inside the notification');
      await tester.pump();
      expect(offeringLoads, 1);
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
      expect(open(), 1);
    });
  });
}

/// Records what it was told, in order.
class _Tracked extends TrackedPaywallCubit {
  _Tracked({
    required super.getOffering,
    required super.purchasePlan,
    required super.restorePurchases,
    required super.isEntitled,
    required super.offeringDecides,
  });

  final events = <String>[];
  Map<String, Object?>? metadataAtView;

  @override
  void viewed(String? offeringId) {
    metadataAtView = state.metadata;
    events.add('viewed $offeringId');
  }

  @override
  void purchased(Plan plan) => events.add('purchased ${plan.id}');

  @override
  void purchaseMissed(Plan plan, PurchaseMiss reason) =>
      events.add('missed ${plan.id} ${reason.code}');

  @override
  void offeringFailed(Failure failure) =>
      events.add('offering failed ${failure.runtimeType}');

  @override
  void restored({required bool entitled}) => events.add('restored $entitled');

  @override
  void restoreFailed(Failure failure) =>
      events.add('restore failed ${failure.runtimeType}');
}

/// A store that charges but leaves the entitlement inactive.
class _NotEntitled implements PurchasePlan {
  @override
  Future<Result<Entitlement>> call(Plan params) async =>
      const Ok(Entitlement.none());
}

/// Answers a purchase with [next] at once, or, without, waits for
/// [complete].
class _HeldPurchase implements PurchasePlan {
  Result<Entitlement>? next;
  Completer<Result<Entitlement>>? _held;

  @override
  Future<Result<Entitlement>> call(Plan params) async {
    if (next case final result?) {
      next = null;
      return result;
    }
    return (_held = Completer()).future;
  }

  void complete(Result<Entitlement> result) => _held!.complete(result);
}

/// The store's offering, named as RevenueCat names one.
class _NamedOffering implements GetOffering {
  @override
  Future<Result<Offering>> call([NoParams params = const NoParams()]) async =>
      const Ok(Offering([monthly], id: 'default'));
}

/// Counts the offering loads.
class _CountingOffering extends GetOffering {
  _CountingOffering(super.repository, this._loaded);

  final void Function() _loaded;

  @override
  Future<Result<Offering>> call([NoParams params = const NoParams()]) {
    _loaded();
    return super.call(params);
  }
}
