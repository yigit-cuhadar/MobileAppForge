import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:forge_ui/src/widgets/busy_ring.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(theme: ForgeTheme.light(), home: child),
    );
    // The footer is measured after the first frame.
    await tester.pump();
  }

  const yearlyTerms =
      'Then [YEARLY PRICE] a year. Cancel anytime in your store settings.';
  const allPlans = [
    SubscriptionPlan(
      name: 'Yearly',
      price: '[YEARLY PRICE] / year',
      terms: yearlyTerms,
      detail: '7 days free',
      tag: 'Save 58%',
    ),
    SubscriptionPlan(
      name: 'Monthly',
      price: '[MONTHLY PRICE] / month',
      terms: 'Renews at [MONTHLY PRICE] a month.',
      detail: 'per month',
    ),
  ];

  const trial = [
    TrialStep(icon: ForgeIcons.lock, title: 'Today', detail: '[WHAT UNLOCKS]'),
    TrialStep(icon: ForgeIcons.star, title: '[DATE]', detail: '[WHEN BILLED]'),
  ];

  SubscriptionPlans paywall(
    List<String> taps, {
    SubscriptionLayout layout = SubscriptionLayout.rows,
    List<SubscriptionPlan> plans = allPlans,
    bool loading = false,
    String? purchasing,
    String? restoring,
    SubscriptionMessage? message,
    bool closable = true,
    List<TrialStep>? timeline,
    Widget? hero,
    Widget benefits = const BenefitList.pictured([
      (picture: SizedBox(), title: '[PREMIUM FEATURE ONE]', tag: null),
    ]),
  }) => SubscriptionPlans(
    hero: hero,
    onClose: closable ? () => taps.add('close') : null,
    title: '[APP NAME] Premium',
    benefits: benefits,
    timeline: timeline,
    layout: layout,
    plans: plans,
    selected: 0,
    onSelected: (i) => taps.add('plan $i'),
    purchaseLabel: 'Start 7-day free trial',
    onPurchase: () => taps.add('purchase'),
    restoreLabel: 'Restore purchases',
    onRestore: () => taps.add('restore'),
    termsLabel: 'Terms of Use',
    onTerms: () => taps.add('terms'),
    privacyLabel: 'Privacy Policy',
    onPrivacy: () => taps.add('privacy'),
    alternativeLabel: layout == SubscriptionLayout.single
        ? 'See monthly plan'
        : null,
    onAlternative: layout == SubscriptionLayout.single
        ? () => taps.add('alternative')
        : null,
    loading: loading,
    purchasing: purchasing,
    restoring: restoring,
    message: message,
  );

  Finder inScroll(Finder finder) =>
      find.ancestor(of: finder, matching: find.byType(Scrollable));

  ForgeButton button(WidgetTester tester, String label) =>
      tester.widget<ForgeButton>(find.widgetWithText(ForgeButton, label));

  testWidgets('rows pick a plan, purchase, restore, open links and close', (
    tester,
  ) async {
    final taps = <String>[];
    await pump(tester, paywall(taps));

    // The tag follows the name; the price sits at the row's end.
    final name = tester.getRect(find.text('Yearly'));
    final tag = tester.getRect(find.text('Save 58%'));
    expect(tag.left, greaterThan(name.right));
    expect(tag.center.dy, closeTo(name.center.dy, 2));
    final column = tester.getRect(
      find.widgetWithText(ForgeButton, 'Start 7-day free trial'),
    );
    expect(
      tester.getRect(find.text('[YEARLY PRICE] / year')).right,
      greaterThan(column.left + column.width * 0.85),
    );
    expect(find.text(yearlyTerms), findsOneWidget);
    await tester.tap(find.text('Monthly'));
    await tester.tap(find.text('Start 7-day free trial'));
    await tester.tap(find.text('Restore purchases'));
    await tester.tap(find.text('Terms of Use'));
    await tester.tap(find.text('Privacy Policy'));
    await tester.tap(find.bySemanticsLabel('Close'));
    expect(taps, [
      'plan 1',
      'purchase',
      'restore',
      'terms',
      'privacy',
      'close',
    ]);
  });

  for (final layout in SubscriptionLayout.values) {
    testWidgets('${layout.name}: a timeline follows the plans', (tester) async {
      await pump(tester, paywall([], layout: layout));
      expect(find.text('[PREMIUM FEATURE ONE]'), findsOneWidget);
      expect(find.byType(TrialTimeline), findsNothing);

      await pump(tester, paywall([], layout: layout, timeline: trial));
      expect(
        tester.getRect(find.text('[YEARLY PRICE] / year')).bottom,
        lessThan(tester.getRect(find.text('[DATE]')).top),
      );
      expect(
        tester.getRect(find.text('[DATE]')).bottom,
        lessThan(tester.getRect(find.text('Start 7-day free trial')).top),
      );
    });
  }

  for (final layout in SubscriptionLayout.values) {
    testWidgets('${layout.name}: the billed amount is the largest price', (
      tester,
    ) async {
      await pump(tester, paywall([], layout: layout));
      final price = tester.widget<Text>(find.text('[YEARLY PRICE] / year'));
      final detail = tester.widget<Text>(find.text('7 days free'));
      final ink = ForgeStyle.of(
        tester.element(find.text('[YEARLY PRICE] / year')),
      ).colors.ink;
      expect(price.style!.fontSize, greaterThan(detail.style!.fontSize!));
      expect(price.style!.color, ink);
    });
  }

  testWidgets('a message in place of the plans hides the timeline', (
    tester,
  ) async {
    await pump(
      tester,
      paywall(
        [],
        timeline: trial,
        message: const SubscriptionMessage.pending(
          title: 'Waiting for approval',
          message: 'Premium unlocks as soon as it is approved.',
        ),
      ),
    );

    expect(find.byType(TrialTimeline), findsNothing);
  });

  testWidgets('Restore, Terms and Privacy share one row under the terms', (
    tester,
  ) async {
    // The test font's square glyphs need a smaller size to fit one row in
    // the paywall's column.
    await pump(
      tester,
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(0.8)),
        child: paywall([]),
      ),
    );

    final restore = tester.getRect(find.text('Restore purchases'));
    expect(
      restore.top,
      greaterThan(tester.getRect(find.text(yearlyTerms)).bottom),
    );
    for (final link in ['Terms of Use', 'Privacy Policy']) {
      expect(tester.getRect(find.text(link)).center.dy, restore.center.dy);
    }
  });

  testWidgets('a hero puts close on the stage, above the title', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final taps = <String>[];
    await pump(
      tester,
      paywall(taps, hero: const Text('[HERO]', key: ValueKey('hero'))),
    );

    final stage = find.byType(HeroStage);
    expect(stage, findsOneWidget);
    expect(
      find.descendant(of: stage, matching: find.bySemanticsLabel('Close')),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('[HERO]'), findsNothing);
    expect(
      tester.getRect(stage).bottom,
      lessThanOrEqualTo(tester.getRect(find.text('[APP NAME] Premium')).top),
    );
    await tester.tap(find.bySemanticsLabel('Close'));
    expect(taps, ['close']);
    semantics.dispose();
  });

  testWidgets('without onClose there is no close button', (tester) async {
    await pump(tester, paywall([], closable: false));

    expect(find.bySemanticsLabel('Close'), findsNothing);
    expect(find.text('[APP NAME] Premium'), findsOneWidget);
  });

  testWidgets('the selected tile reads as selected, its tag on its edge', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pump(
      tester,
      paywall(
        [],
        layout: SubscriptionLayout.tiles,
        plans: const [
          SubscriptionPlan(
            name: 'Yearly',
            price: '[YEARLY PRICE]',
            terms: yearlyTerms,
            detail: '[A MONTH]\n7 days free',
            tag: 'Save 58%',
          ),
          SubscriptionPlan(
            name: 'Monthly',
            price: '[MONTHLY PRICE]',
            terms: 'Renews at [MONTHLY PRICE] a month.',
            detail: 'per month',
          ),
        ],
      ),
    );

    expect(find.byType(RadioMark), findsNothing);
    final badge = tester.getRect(find.text('Save 58%'));
    final name = tester.getRect(find.text('Yearly'));
    // On the tile's top edge, above its name.
    expect(badge.bottom, lessThan(name.top));
    expect(tester.getRect(find.text('Monthly')).top, closeTo(name.top, 1));
    expect(
      tester.getSemantics(find.text('Yearly')),
      matchesSemantics(
        isButton: true,
        isSelected: true,
        hasSelectedState: true,
        isInMutuallyExclusiveGroup: true,
        hasTapAction: true,
        label: 'Yearly\n[YEARLY PRICE]\n[A MONTH]\n7 days free\nSave 58%',
      ),
    );
    semantics.dispose();
  });

  testWidgets('single shows the selected plan and its link to the other', (
    tester,
  ) async {
    final taps = <String>[];
    await pump(tester, paywall(taps, layout: SubscriptionLayout.single));

    expect(find.text('Monthly'), findsNothing);
    expect(find.text('7 days free'), findsOneWidget);
    expect(find.text('Save 58%'), findsNothing);
    await tester.tap(find.text('See monthly plan'));
    expect(taps, ['alternative']);
  });

  for (final layout in SubscriptionLayout.values) {
    testWidgets('${layout.name}: an offer is a tag on its plan', (
      tester,
    ) async {
      final taps = <String>[];
      await pump(
        tester,
        paywall(
          taps,
          layout: layout,
          plans: const [
            SubscriptionPlan(
              name: 'Yearly',
              price: '1 month free, then [YEARLY PRICE] / year',
              terms: yearlyTerms,
              offer: 'Welcome back · 1 month free',
            ),
            SubscriptionPlan(
              name: 'Monthly',
              price: '[MONTHLY PRICE] / month',
              terms: 'Renews at [MONTHLY PRICE] a month.',
            ),
          ],
        ),
      );

      final tag = find.widgetWithText(ForgeTag, 'Welcome back · 1 month free');
      expect(tag, findsOneWidget);
      expect(tester.widget<ForgeTag>(tag).kind, ForgeTagKind.record);
      if (layout != SubscriptionLayout.single) {
        await tester.tap(tag);
        expect(taps, ['plan 0']);
      }
    });
  }

  testWidgets('loading is a skeleton with Restore and the links', (
    tester,
  ) async {
    final taps = <String>[];
    await pump(tester, paywall(taps, plans: const [], loading: true));

    expect(find.byType(SkeletonBar), findsWidgets);
    expect(find.text('[APP NAME] Premium'), findsNothing);
    expect(find.text('Start 7-day free trial'), findsNothing);
    await tester.tap(find.text('Restore purchases'));
    await tester.tap(find.text('Terms of Use'));
    expect(taps, ['restore', 'terms']);
  });

  testWidgets('purchasing spins the main button and holds plans and Restore', (
    tester,
  ) async {
    final taps = <String>[];
    await pump(
      tester,
      paywall(taps, purchasing: 'Confirming with the App Store'),
    );

    expect(button(tester, 'Confirming with the App Store').loading, isTrue);
    await tester.tap(find.text('Monthly'));
    await tester.tap(find.text('Restore purchases'), warnIfMissed: false);
    await tester.tap(find.text('Confirming with the App Store'));
    expect(taps, isEmpty);
  });

  testWidgets('restoring turns the main button off and spins Restore', (
    tester,
  ) async {
    final taps = <String>[];
    await pump(tester, paywall(taps, restoring: 'Restoring purchases'));

    expect(button(tester, 'Start 7-day free trial').onPressed, isNull);
    expect(find.byType(BusyRing), findsOneWidget);
    await tester.tap(find.text('Restoring purchases'));
    await tester.tap(find.text('Monthly'));
    expect(taps, isEmpty);
  });

  testWidgets('failed prices: Retry, a disabled main button and no terms', (
    tester,
  ) async {
    final taps = <String>[];
    await pump(
      tester,
      paywall(
        taps,
        plans: const [],
        message: SubscriptionMessage.failed(
          title: "Couldn't load plans",
          message: 'Check your connection.',
          actionLabel: 'Retry',
          onAction: () => taps.add('retry'),
        ),
      ),
    );

    expect(find.text(yearlyTerms), findsNothing);
    expect(button(tester, 'Retry').variant, ForgeButtonVariant.outline);
    expect(button(tester, 'Start 7-day free trial').onPressed, isNull);
    await tester.tap(find.text('Retry'));
    await tester.tap(find.text('Restore purchases'));
    expect(taps, ['retry', 'restore']);
  });

  testWidgets('store unavailable: one line, Retry, no plans or terms', (
    tester,
  ) async {
    final taps = <String>[];
    await pump(
      tester,
      paywall(
        taps,
        message: SubscriptionMessage.unavailable(
          message: 'Purchases are not available yet. Try again later.',
          actionLabel: 'Retry',
          onAction: () => taps.add('retry'),
        ),
      ),
    );

    expect(find.text('Yearly'), findsNothing);
    expect(find.text(yearlyTerms), findsNothing);
    expect(button(tester, 'Start 7-day free trial').onPressed, isNull);
    await tester.tap(find.text('Retry'));
    expect(taps, ['retry']);
  });

  testWidgets('waiting for approval keeps the terms; Got it goes on', (
    tester,
  ) async {
    final taps = <String>[];
    await pump(
      tester,
      paywall(
        taps,
        message: SubscriptionMessage.pending(
          title: 'Waiting for approval',
          message: 'Premium unlocks as soon as it is approved.',
          actionLabel: 'Got it',
          onAction: () => taps.add('ok'),
        ),
      ),
    );

    expect(find.text('Yearly'), findsNothing);
    expect(find.text(yearlyTerms), findsOneWidget);
    expect(button(tester, 'Got it').variant, ForgeButtonVariant.secondary);
    await tester.tap(find.text('Start 7-day free trial'));
    await tester.tap(find.text('Got it'));
    expect(taps, ['ok']);
  });

  testWidgets('waiting for approval without an action has no button', (
    tester,
  ) async {
    await pump(
      tester,
      paywall(
        [],
        closable: false,
        message: const SubscriptionMessage.pending(
          title: 'Waiting for approval',
          message: 'Premium unlocks as soon as it is approved.',
        ),
      ),
    );

    expect(find.text('Waiting for approval'), findsOneWidget);
    expect(find.text('Got it'), findsNothing);
  });

  testWidgets('the footer is pinned while it takes at most half the page', (
    tester,
  ) async {
    await pump(tester, paywall([]));

    expect(inScroll(find.text('Restore purchases')), findsNothing);
    expect(inScroll(find.text('Yearly')), findsWidgets);
  });

  testWidgets('a footer taller than half the page scrolls with it', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(390, 420)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pump(tester, paywall([]));

    expect(inScroll(find.text('Restore purchases')), findsWidgets);
    await tester.scrollUntilVisible(find.text('Privacy Policy'), 100);
    expect(tester.takeException(), isNull);
  });

  /// Every plan can be scrolled clear of the main button: none of them is
  /// left under a pinned footer.
  Future<void> expectPlansClearOfFooter(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    final button = find.widgetWithText(ForgeButton, 'Start 7-day free trial');
    for (final plan in ['Yearly', 'Monthly']) {
      await tester.scrollUntilVisible(find.text(plan), 50);
      await tester.pump();
      final top = tester.getTopLeft(button).dy;
      expect(
        tester.getBottomLeft(find.text(plan)).dy,
        lessThanOrEqualTo(top),
        reason: '$plan sits under the main button',
      );
    }
    await tester.scrollUntilVisible(find.text('Privacy Policy'), 50);
    expect(tester.takeException(), isNull);
  }

  testWidgets('at 3x text every plan scrolls clear of the footer', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pump(
      tester,
      MediaQuery.withClampedTextScaling(
        minScaleFactor: 3,
        maxScaleFactor: 3,
        child: paywall([]),
      ),
    );

    await expectPlansClearOfFooter(tester);
  });

  testWidgets('on a 390x600 page every plan scrolls clear of the footer', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(390, 600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pump(tester, paywall([]));

    expect(inScroll(find.text('Restore purchases')), findsNothing);
    await expectPlansClearOfFooter(tester);
  });

  group('on a 402x874 phone the plans, prices and button need no scroll', () {
    const terms =
        r'7 days free, then $39.99 per year. Renews automatically; cancel any '
        'time in your store settings.';
    const plans = {
      SubscriptionLayout.rows: [
        SubscriptionPlan(
          name: 'Yearly',
          price: r'$39.99 / year',
          terms: terms,
          detail: r'$3.33 a month',
          tag: 'Save 58%',
        ),
        SubscriptionPlan(
          name: 'Monthly',
          price: r'$7.99 / month',
          terms: terms,
        ),
      ],
      SubscriptionLayout.tiles: [
        SubscriptionPlan(
          name: 'Yearly',
          price: r'$39.99',
          terms: terms,
          detail: '\$3.33 a month\n7 days free',
          tag: 'Save 58%',
        ),
        SubscriptionPlan(
          name: 'Monthly',
          price: r'$7.99',
          terms: terms,
          detail: 'per month',
        ),
      ],
      SubscriptionLayout.single: [
        SubscriptionPlan(
          name: 'Yearly · 7 days free',
          price: r'$39.99 / year',
          terms: terms,
          detail: r'That is $3.33 a month.',
        ),
        SubscriptionPlan(
          name: 'Monthly',
          price: r'$7.99 / month',
          terms: terms,
        ),
      ],
    };
    // Measured in the real font: the test font's glyphs are square.
    setUpAll(() async {
      for (final (family, files) in [
        ('packages/forge_ui/Geist', ['Regular', 'Medium', 'SemiBold', 'Bold']),
        ('packages/forge_ui/GeistMono', ['Regular', 'Medium', 'SemiBold']),
      ]) {
        final loader = FontLoader(family);
        for (final file in files) {
          final name = family.split('/').last;
          loader.addFont(
            File('fonts/$name-$file.ttf')
                .readAsBytes()
                .then((bytes) => ByteData.sublistView(bytes)),
          );
        }
        await loader.load();
      }
    });
    final arms = <String, Widget>{
      'pictured': BenefitList.pictured([
        for (final (i, title) in [
          "Know what's ready to train",
          'See your strength climb',
          'Your next weight, worked out',
        ].indexed)
          (
            picture: const SizedBox(),
            title: title,
            tag: i == 0 ? 'You said: I had little time' : null,
          ),
      ]),
      'table': const PlanComparison(
        first: 'Free',
        second: 'Premium',
        features: [
          (label: 'Log workouts and history', first: true, second: true),
          (label: 'Every ready-made program', first: false, second: true),
          (label: 'Charts beyond 2 weeks', first: false, second: true),
          (label: 'Recovery map', first: false, second: true),
        ],
        yesLabel: 'yes',
        noLabel: 'no',
      ),
    };
    const steps = [
      TrialStep(icon: ForgeIcons.lock, title: 'Today', detail: 'Full access'),
      TrialStep(
        icon: ForgeIcons.notifications,
        title: 'Dec 16',
        detail: 'We remind you',
      ),
      TrialStep(
        icon: ForgeIcons.star,
        title: 'Dec 18',
        detail: r'$39.99 / year',
      ),
    ];

    for (final MapEntry(key: layout, value: options) in plans.entries) {
      for (final MapEntry(key: arm, value: benefits) in arms.entries) {
        testWidgets('${layout.name}, $arm', (tester) async {
          tester.view
            ..physicalSize = const Size(402, 874)
            ..devicePixelRatio = 1
            ..padding = const FakeViewPadding(top: 62, bottom: 34);
          addTearDown(tester.view.reset);
          await pump(
            tester,
            paywall(
              [],
              layout: layout,
              plans: options,
              benefits: benefits,
              // The app's hero: one card about 106px tall.
              hero: const SizedBox(height: 106),
              timeline: steps,
            ),
          );

          final button = tester.getRect(find.text('Start 7-day free trial'));
          expect(button.bottom, lessThanOrEqualTo(874 - 34));
          for (final price in options.take(
            layout == SubscriptionLayout.single ? 1 : 2,
          )) {
            final rect = tester.getRect(find.text(price.price).first);
            expect(rect.bottom, lessThan(button.top), reason: price.price);
          }
          expect(
            tester.getRect(find.text('Dec 18')).bottom,
            lessThan(button.top),
          );
          final scroll = tester.state<ScrollableState>(
            find.byType(Scrollable).first,
          );
          // Nothing is left below the fold either.
          expect(scroll.position.maxScrollExtent, 0);
        });
      }
    }
  });
}
