import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

import 'trial_timeline.dart';

const _yearlyTerms =
    'Then [YEARLY PRICE] a year. Cancel anytime in your store settings.';
const _monthlyTerms =
    'Renews at [MONTHLY PRICE] a month. Cancel anytime in your store '
    'settings.';

const _winBack = 'Welcome back · [OFFER] free';

/// The plans as the app words them for each layout; [winBack] for a lapsed
/// subscriber the store offers [OFFER] free on every plan.
List<SubscriptionPlan> _plans(
  SubscriptionLayout layout, {
  bool winBack = false,
}) => winBack
    ? _winBackPlans(layout)
    : switch (layout) {
        SubscriptionLayout.rows => const [
          SubscriptionPlan(
            name: 'Yearly',
            price: '[YEARLY PRICE] / year',
            terms: _yearlyTerms,
            tag: 'Best value',
          ),
          SubscriptionPlan(
            name: 'Monthly',
            price: '[MONTHLY PRICE] / month',
            terms: _monthlyTerms,
          ),
        ],
        SubscriptionLayout.tiles => const [
          SubscriptionPlan(
            name: 'Yearly',
            price: '[YEARLY PRICE]',
            terms: _yearlyTerms,
            detail: '7 days free',
          ),
          SubscriptionPlan(
            name: 'Monthly',
            price: '[MONTHLY PRICE]',
            terms: _monthlyTerms,
            detail: 'billed monthly',
          ),
        ],
        SubscriptionLayout.single => const [
          SubscriptionPlan(
            name: 'Yearly · 7 days free',
            price: '[YEARLY PRICE] / year',
            terms: _yearlyTerms,
            detail: 'That is [MONTHLY EQUIVALENT] a month.',
          ),
          SubscriptionPlan(
            name: 'Monthly',
            price: '[MONTHLY PRICE] / month',
            terms: _monthlyTerms,
            detail: 'Billed monthly.',
          ),
        ],
      };

List<SubscriptionPlan> _winBackPlans(SubscriptionLayout layout) =>
    switch (layout) {
      SubscriptionLayout.rows => const [
        SubscriptionPlan(
          name: 'Yearly',
          price: '[OFFER] free, then [YEARLY PRICE] / year',
          terms: _yearlyTerms,
          tag: 'Best value',
          offer: _winBack,
        ),
        SubscriptionPlan(
          name: 'Monthly',
          price: '[OFFER] free, then [MONTHLY PRICE] / month',
          terms: _monthlyTerms,
          offer: _winBack,
        ),
      ],
      SubscriptionLayout.tiles => const [
        SubscriptionPlan(
          name: 'Yearly',
          price: '[YEARLY PRICE]',
          terms: _yearlyTerms,
          detail: '[OFFER] free',
          offer: _winBack,
        ),
        SubscriptionPlan(
          name: 'Monthly',
          price: '[MONTHLY PRICE]',
          terms: _monthlyTerms,
          detail: '[OFFER] free',
          offer: _winBack,
        ),
      ],
      SubscriptionLayout.single => const [
        SubscriptionPlan(
          name: 'Yearly · [OFFER] free',
          price: '[YEARLY PRICE] / year',
          terms: _yearlyTerms,
          detail: 'That is [MONTHLY EQUIVALENT] a month.',
          offer: _winBack,
        ),
        SubscriptionPlan(
          name: 'Monthly · [OFFER] free',
          price: '[MONTHLY PRICE] / month',
          terms: _monthlyTerms,
          offer: _winBack,
        ),
      ],
    };

SubscriptionPlans _paywall(
  BuildContext context, {
  required SubscriptionLayout layout,
  int selected = 0,
  String purchaseLabel = 'Start 7-day free trial',
  bool noPlans = false,
  bool loading = false,
  String? purchasing,
  String? restoring,
  SubscriptionMessage? message,
  bool closable = true,
  bool winBack = false,
  bool timeline = false,
  bool hero = false,
  bool comparison = false,
}) {
  final single = layout == SubscriptionLayout.single;
  return SubscriptionPlans(
    onClose: closable ? () {} : null,
    title: '[APP NAME] Premium',
    lead: '[FREE FEATURES] stay free.',
    hero: hero ? const _Hero() : null,
    benefits: comparison
        ? const PlanComparison(
            first: '[FREE]',
            second: '[PREMIUM]',
            features: [
              (label: '[FEATURE ONE]', first: true, second: true),
              (label: '[FEATURE TWO]', first: false, second: true),
              (label: '[FEATURE THREE]', first: false, second: true),
            ],
            yesLabel: 'yes',
            noLabel: 'no',
          )
        : BenefitList.pictured([
            for (final (icon, n) in [
              (ForgeIcons.showChart, 'ONE'),
              (ForgeIcons.trendingUp, 'TWO'),
            ])
              (
                picture: ForgeIcon(
                  icon,
                  size: 28,
                  color: ForgeStyle.of(context).colors.accent,
                ),
                title: '[PREMIUM FEATURE $n]',
                detail: '[WHAT IT DOES, IN ONE LINE]',
                tag: n == 'ONE' ? 'You said: [ANSWER]' : null,
              ),
          ]),
    timeline: timeline ? trialSteps : null,
    layout: layout,
    plans: loading || noPlans ? const [] : _plans(layout, winBack: winBack),
    selected: selected,
    onSelected: (_) {},
    purchaseLabel: purchaseLabel,
    onPurchase: () {},
    restoreLabel: 'Restore purchases',
    onRestore: () {},
    termsLabel: 'Terms of Use',
    onTerms: () {},
    privacyLabel: 'Privacy Policy',
    onPrivacy: () {},
    alternativeLabel: single ? 'See monthly plan' : null,
    onAlternative: single ? () {} : null,
    loading: loading,
    purchasing: purchasing,
    restoring: restoring,
    message: message,
  );
}

SubscriptionLayout _layout(BuildContext context) =>
    context.knobs.object.segmented(
      label: 'Layout',
      options: SubscriptionLayout.values,
      labelBuilder: (layout) => layout.name,
    );

@widgetbook.UseCase(name: 'A · rows', type: SubscriptionPlans)
Widget rowsPaywall(BuildContext context) =>
    _paywall(context, layout: SubscriptionLayout.rows);

@widgetbook.UseCase(name: 'B · tiles', type: SubscriptionPlans)
Widget tilesPaywall(BuildContext context) =>
    _paywall(context, layout: SubscriptionLayout.tiles);

@widgetbook.UseCase(name: 'C · single plan', type: SubscriptionPlans)
Widget singlePaywall(BuildContext context) =>
    _paywall(context, layout: SubscriptionLayout.single);

/// A plan with a trial chosen: its timeline under the benefits.
@widgetbook.UseCase(name: 'Trial timeline', type: SubscriptionPlans)
Widget timelinePaywall(BuildContext context) => _paywall(
  context,
  layout: _layout(context),
  timeline: true,
  purchaseLabel: 'Try for [ZERO PRICE]',
);

/// The hero on a stage at the top, close on it; the benefits as pictured
/// rows or as a comparison table.
@widgetbook.UseCase(name: 'Hero and trial', type: SubscriptionPlans)
Widget heroPaywall(BuildContext context) => _paywall(
  context,
  layout: _layout(context),
  hero: true,
  timeline: true,
  comparison: context.knobs.boolean(label: 'Comparison table'),
  purchaseLabel: 'Try for [ZERO PRICE]',
);

/// A stand-in for the app's hero: a card with a note floating by it.
class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      const Positioned(
        left: Gap.sm,
        right: Gap.sm,
        top: 0,
        child: SurfaceCard(
          child: Padding(
            padding: EdgeInsets.all(Gap.md),
            child: Text('[A REAL PART OF THE APP]'),
          ),
        ),
      ),
      Positioned(
        right: 0,
        bottom: 0,
        child: StageNote(
          leading: ForgeIcon(
            ForgeIcons.check,
            size: 16,
            color: ForgeStyle.of(context).colors.success,
          ),
          caption: '[CAPTION]',
          text: '[SHORT VALUE]',
        ),
      ),
    ],
  );
}

/// A paywall the store setup marks as not dismissible: no close button.
@widgetbook.UseCase(name: 'Not dismissible', type: SubscriptionPlans)
Widget hardPaywall(BuildContext context) =>
    _paywall(context, layout: _layout(context), closable: false);

/// At 3x text the footer outgrows half the page and scrolls with it.
@widgetbook.UseCase(name: 'Large text', type: SubscriptionPlans)
Widget largeTextPaywall(BuildContext context) =>
    MediaQuery.withClampedTextScaling(
      minScaleFactor: 3,
      maxScaleFactor: 3,
      child: _paywall(context, layout: _layout(context)),
    );

/// A plan without a trial chosen: its own button label and terms.
@widgetbook.UseCase(name: 'Plan without a trial', type: SubscriptionPlans)
Widget noTrialPaywall(BuildContext context) => _paywall(
  context,
  layout: SubscriptionLayout.rows,
  selected: 1,
  purchaseLabel: 'Subscribe',
);

/// A lapsed subscriber the store offers a win-back: a tag on every plan.
@widgetbook.UseCase(name: 'Win-back offer', type: SubscriptionPlans)
Widget winBackPaywall(BuildContext context) => _paywall(
  context,
  layout: _layout(context),
  winBack: true,
  purchaseLabel: 'Start free [OFFER PERIOD]',
);

@widgetbook.UseCase(name: 'Loading', type: SubscriptionPlans)
Widget loadingPaywall(BuildContext context) =>
    _paywall(context, layout: _layout(context), loading: true);

@widgetbook.UseCase(name: 'Purchasing', type: SubscriptionPlans)
Widget purchasingPaywall(BuildContext context) => _paywall(
  context,
  layout: _layout(context),
  purchasing: 'Confirming with the store',
);

@widgetbook.UseCase(name: 'Restoring', type: SubscriptionPlans)
Widget restoringPaywall(BuildContext context) => _paywall(
  context,
  layout: _layout(context),
  restoring: 'Restoring purchases',
);

@widgetbook.UseCase(name: "Couldn't load plans", type: SubscriptionPlans)
Widget failedPaywall(BuildContext context) => _paywall(
  context,
  layout: SubscriptionLayout.rows,
  noPlans: true,
  purchaseLabel: 'Subscribe',
  message: SubscriptionMessage.failed(
    title: "Couldn't load plans",
    message: 'Check your connection. Everything free keeps working.',
    actionLabel: 'Retry',
    onAction: () {},
  ),
);

@widgetbook.UseCase(name: 'Store unavailable', type: SubscriptionPlans)
Widget unavailablePaywall(BuildContext context) => _paywall(
  context,
  layout: SubscriptionLayout.rows,
  message: SubscriptionMessage.unavailable(
    message: 'Purchases are not available yet. Try again later.',
    actionLabel: 'Retry',
    onAction: () {},
  ),
);

@widgetbook.UseCase(name: 'Waiting for approval', type: SubscriptionPlans)
Widget pendingPaywall(BuildContext context) => _paywall(
  context,
  layout: SubscriptionLayout.rows,
  message: SubscriptionMessage.pending(
    title: 'Waiting for approval',
    message:
        "Your purchase is waiting for approval. Premium unlocks as soon as "
        "it's approved.",
    actionLabel: 'Got it',
    onAction: () {},
  ),
);

/// A paywall that cannot be dismissed waits for the approval.
@widgetbook.UseCase(
  name: 'Waiting for approval, not dismissible',
  type: SubscriptionPlans,
)
Widget hardPendingPaywall(BuildContext context) => _paywall(
  context,
  layout: SubscriptionLayout.rows,
  closable: false,
  message: const SubscriptionMessage.pending(
    title: 'Waiting for approval',
    message:
        "Your purchase is waiting for approval. Premium unlocks as soon as "
        "it's approved.",
  ),
);

/// The app's snackbar after Restore found nothing; the plans stay.
@widgetbook.UseCase(name: 'Nothing to restore', type: SubscriptionPlans)
Widget nothingToRestorePaywall(BuildContext context) => Stack(
  children: [
    _paywall(context, layout: _layout(context)),
    const PositionedDirectional(
      start: Gap.md,
      end: Gap.md,
      bottom: Gap.md,
      child: ForgeSnackbar(message: 'Nothing to restore.'),
    ),
  ],
);
