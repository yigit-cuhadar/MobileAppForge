import 'package:material_ui/material_ui.dart';

import '../icons/forge_icon.dart';
import '../icons/forge_icons.dart';
import '../spacing.dart';
import '../theme/forge_preset.dart';
import '../theme/forge_style.dart';
import '../theme/forge_theme.dart';
import 'benefit_list.dart';
import 'hero_stage.dart';
import 'page_body.dart';
import 'plan_comparison.dart';
import 'card_frame.dart';
import 'forge_app_bar.dart';
import 'forge_button.dart';
import 'forge_icon_button.dart';
import 'forge_tag.dart';
import 'radio_mark.dart';
import 'skeleton.dart';
import 'trial_timeline.dart';

/// How [SubscriptionPlans] lays out its plans; one is picked per user for
/// an A/B/C test.
enum SubscriptionLayout {
  /// Rows one under another, each with a radio.
  rows,

  /// Tiles side by side, no radio. The default arm.
  tiles,

  /// The selected plan alone, with a link to the other one.
  single,
}

/// One plan as the app words it for the layout in use.
class SubscriptionPlan {
  const SubscriptionPlan({
    required this.name,
    required this.price,
    required this.terms,
    this.detail,
    this.tag,
    this.offer,
  });

  /// "Yearly"; in the single layout the muted line over the price
  /// ("Yearly · 7 days free").
  final String name;

  /// "$59.99 / year" in rows (at the row's end) and single, "$59.99" in
  /// tiles: the amount billed. Every layout draws it as the plan's most
  /// conspicuous price, larger and darker than [detail], [tag] and
  /// [offer], as the App Store's guideline 3.1.2(c) requires.
  final String price;

  /// The full renewal terms under the main button while this plan is
  /// chosen.
  final String terms;

  /// The muted line under the name in rows ("$3.33 a month") and under
  /// the price in single ("That is $5.00 a month.") and tiles, where it may
  /// run on two lines ("$3.33 a month\n7 days free").
  final String? detail;

  /// What sets the plan apart ("Save 58%"): a record tag beside the name
  /// in rows, a success badge on the tile's top edge in tiles; not in
  /// single.
  final String? tag;

  /// An offer this user gets, as a record tag under the plan's lines in
  /// every layout ("Welcome back · 1 month free").
  final String? offer;
}

enum _MessageKind { failed, unavailable, pending }

/// A card in the place of the plans, with one button (a pending one may
/// have none). The main button is off while it shows.
class SubscriptionMessage {
  /// The prices could not be loaded: the card sits under the header, and
  /// the main button shows without the terms.
  const SubscriptionMessage.failed({
    required String this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  }) : _kind = _MessageKind.failed;

  /// The store cannot sell here (a ban icon and one line); no terms.
  const SubscriptionMessage.unavailable({
    required this.message,
    required this.actionLabel,
    required this.onAction,
  }) : title = null,
       _kind = _MessageKind.unavailable;

  /// A purchase waits for approval (Ask to Buy); [onAction] ("Got it") lets
  /// the user go on. Without them the card has no button: a paywall that
  /// cannot be dismissed waits for the approval.
  const SubscriptionMessage.pending({
    required String this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  }) : assert(
         (actionLabel == null) == (onAction == null),
         'Give the action a label and a callback together.',
       ),
       _kind = _MessageKind.pending;

  final String? title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final _MessageKind _kind;
}

/// With a [hero], the bar and the hero sit on a [HeroStage] at the very
/// top, under the status bar, the close button in light colours; the
/// stage scrolls with the page.
///
/// The paywall page: close (unless [onClose] is null) on the left of an
/// untitled bar, then the [title] and the [benefits]; the [plans] in the
/// given [layout] at the bottom of the scrolling part with the trial
/// [timeline], given, under them; then the footer: the main button, the
/// chosen plan's terms, and Restore, Terms and Privacy in one row. The
/// footer is pinned while it takes at most half the page; taller (large
/// text) it scrolls with the page, last. Kept short, so that on a phone
/// the plans, their prices and the button show without scrolling.
///
/// While prices are [loading] the header, plans and main button are a
/// skeleton. [purchasing] and [restoring] name the work running, shown
/// with a spinner on its button; a [message] replaces the plans. The app
/// shows Restore's result as a snackbar and closes the paywall on success.
class SubscriptionPlans extends StatelessWidget {
  const SubscriptionPlans({
    super.key,
    this.onClose,
    required this.title,
    this.hero,
    required this.benefits,
    this.timeline,
    required this.layout,
    required this.plans,
    required this.selected,
    required this.onSelected,
    required this.purchaseLabel,
    required this.onPurchase,
    required this.restoreLabel,
    required this.onRestore,
    required this.termsLabel,
    required this.onTerms,
    required this.privacyLabel,
    required this.onPrivacy,
    this.alternativeLabel,
    this.onAlternative,
    this.loading = false,
    this.purchasing,
    this.restoring,
    this.message,
  }) : assert(
         (alternativeLabel == null) == (onAlternative == null),
         'Give the single layout\'s link a label and an action together.',
       );

  /// Null hides the close button (a paywall that cannot be dismissed);
  /// the bar keeps its height.
  final VoidCallback? onClose;
  final String title;

  /// What Premium looks like, on the stage (decorative), at its own
  /// height, inset by Gap.md; keep it short (one card).
  final Widget? hero;

  /// What the plans give: a [BenefitList.pictured] or a [PlanComparison].
  final Widget benefits;

  /// A free trial's steps, as a strip under the plans in every layout; the
  /// app passes them while a plan with a trial is chosen. Not shown while
  /// a [message] replaces the plans.
  final List<TrialStep>? timeline;
  final SubscriptionLayout layout;

  /// Empty while [loading] or when the prices failed.
  final List<SubscriptionPlan> plans;

  /// The index of the chosen plan; the single layout shows only this one.
  final int selected;
  final ValueChanged<int> onSelected;

  /// "Start 7-day free trial", "Subscribe".
  final String purchaseLabel;
  final VoidCallback onPurchase;
  final String restoreLabel;
  final VoidCallback onRestore;
  final String termsLabel;
  final VoidCallback onTerms;
  final String privacyLabel;
  final VoidCallback onPrivacy;

  /// The single layout's link to the other plan ("See monthly plan").
  final String? alternativeLabel;
  final VoidCallback? onAlternative;
  final bool loading;

  /// While a purchase runs: the main button's label ("Confirming with the
  /// store"), next to a spinner. Plan choice and Restore take no taps.
  final String? purchasing;

  /// While purchases are restored: Restore's label, next to a spinner; the
  /// main button is off.
  final String? restoring;
  final SubscriptionMessage? message;

  // Plan boxes drawn while prices load, before the app knows its plans.
  static const _skeletonPlans = 2;

  bool get _busy => purchasing != null || restoring != null;

  SubscriptionPlan? get _chosen =>
      selected >= 0 && selected < plans.length ? plans[selected] : null;

  @override
  Widget build(BuildContext context) {
    final message = this.message;
    final failed = message?._kind == _MessageKind.failed;
    final hero = this.hero;
    final page = _PinOrScroll(
      stage: hero == null
          ? null
          : HeroStage(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: MediaQuery.paddingOf(context).top),
                  _bar(context, onStage: true),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Gap.md,
                      0,
                      Gap.md,
                      Gap.md,
                    ),
                    child: ExcludeSemantics(child: hero),
                  ),
                ],
              ),
            ),
      top: [
        if (hero != null) const SizedBox(height: Gap.sm),
        if (loading) const _HeaderSkeleton() else _header(context),
        if (failed) ...[const SizedBox(height: Gap.md), _MessageCard(message!)],
      ],
      bottom: message != null && !failed
          ? _MessageCard(message)
          : failed
          ? null
          : _plans(context),
      footer: _footer(),
    );
    return Scaffold(
      // Sideways the stage reaches both edges and PageBody keeps the rest
      // in the safe area.
      body: SafeArea(
        top: hero == null,
        left: false,
        right: false,
        child: hero != null
            ? page
            : PageBody(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _bar(context, onStage: false),
                    Expanded(child: page),
                  ],
                ),
              ),
      ),
    );
  }

  /// The untitled bar: close at the start, unless [onClose] is null.
  Widget _bar(BuildContext context, {required bool onStage}) {
    final label = MaterialLocalizations.of(context).closeButtonTooltip;
    return SizedBox(
      height: ForgeAppBar.height,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.xs),
        child: onClose == null
            ? null
            : Align(
                alignment: AlignmentDirectional.centerStart,
                child: onStage
                    ? ForgeIconButton(
                        icon: ForgeIcons.close,
                        label: label,
                        onPressed: onClose,
                        variant: ForgeIconButtonVariant.onFeatured,
                      )
                    : ForgeAppBarAction.icon(
                        icon: ForgeIcons.close,
                        label: label,
                        onPressed: onClose,
                      ),
              ),
      ),
    );
  }

  Widget _header(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Gap.xs, Gap.xs, Gap.xs, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Gap.xs,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.headlineMedium!
              .copyWith(fontSize: 26, height: 30 / 26, letterSpacing: -0.52),
        ),
        const SizedBox(height: Gap.xs),
        benefits,
      ],
    ),
  );

  /// The plans, and the trial's strip under them while one is given.
  Widget _plans(BuildContext context) {
    final timeline = this.timeline;
    if (timeline == null || loading) return _choice();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Gap.sm,
      children: [
        _choice(),
        TrialTimeline(steps: timeline),
      ],
    );
  }

  Widget _choice() {
    if (loading) {
      return _arrange(
        layout == SubscriptionLayout.single ? 1 : _skeletonPlans,
        (_) => _PlanSkeleton(radio: layout == SubscriptionLayout.rows),
      );
    }
    final alternativeLabel = this.alternativeLabel;
    if (layout == SubscriptionLayout.single) {
      final plan = _chosen;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Gap.xs,
        children: [
          if (plan != null) _SinglePlan(plan),
          if (alternativeLabel != null)
            Center(
              child: ForgeButton(
                label: alternativeLabel,
                onPressed: _busy ? null : onAlternative,
                variant: ForgeButtonVariant.text,
                size: ForgeButtonSize.small,
              ),
            ),
        ],
      );
    }
    return _arrange(
      plans.length,
      (i) => _PlanBox(
        plan: plans[i],
        chosen: i == selected,
        tile: layout == SubscriptionLayout.tiles,
        onTap: _busy ? null : () => onSelected(i),
      ),
    );
  }

  Widget _arrange(int count, Widget Function(int index) box) =>
      layout == SubscriptionLayout.tiles
      ? IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Gap.sm,
            children: [for (var i = 0; i < count; i++) Expanded(child: box(i))],
          ),
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Gap.sm,
          children: [for (var i = 0; i < count; i++) box(i)],
        );

  Widget _footer() {
    final kind = message?._kind;
    final terms =
        loading ||
            kind == _MessageKind.failed ||
            kind == _MessageKind.unavailable
        ? null
        : _chosen?.terms;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.md, 0, Gap.md, Gap.xs),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Gap.sm,
        children: [
          if (loading)
            const SkeletonBar(
              widthFactor: 1,
              height: ForgeTheme.buttonHeightLg,
              radius: ForgeRadii.button,
            )
          else
            ForgeButton(
              label: purchasing ?? purchaseLabel,
              onPressed: restoring == null && message == null
                  ? onPurchase
                  : null,
              loading: purchasing != null,
              size: ForgeButtonSize.large,
            ),
          if (terms != null) _Terms(terms),
          // Large text wraps the links instead of cutting them.
          Wrap(
            alignment: WrapAlignment.center,
            spacing: Gap.sm,
            children: [
              IgnorePointer(
                ignoring: purchasing != null,
                child: ForgeButton(
                  label: restoring ?? restoreLabel,
                  onPressed: onRestore,
                  loading: restoring != null,
                  variant: ForgeButtonVariant.text,
                  size: ForgeButtonSize.small,
                ),
              ),
              ForgeButton(
                label: termsLabel,
                onPressed: onTerms,
                variant: ForgeButtonVariant.text,
                size: ForgeButtonSize.small,
              ),
              ForgeButton(
                label: privacyLabel,
                onPressed: onPrivacy,
                variant: ForgeButtonVariant.text,
                size: ForgeButtonSize.small,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The page above [footer]: [top] at the top and [bottom] (the plans) at
/// the foot of the room left. The footer is pinned to the bottom while it
/// takes at most half the height; taller, the whole page scrolls as one,
/// the footer last. Either way the page scrolls when it does not fit, so
/// nothing is left under the footer.
class _PinOrScroll extends StatefulWidget {
  const _PinOrScroll({
    required this.stage,
    required this.top,
    required this.bottom,
    required this.footer,
  });

  /// Edge to edge above [top].
  final Widget? stage;
  final List<Widget> top;
  final Widget? bottom;
  final Widget footer;

  @override
  State<_PinOrScroll> createState() => _PinOrScrollState();
}

class _PinOrScrollState extends State<_PinOrScroll> {
  final _footer = GlobalKey();
  bool _pinned = false;
  double _height = 0;

  /// Runs after layout, when the footer's height is known; starts unpinned
  /// so the first frame never overflows.
  void _measure() {
    if (!mounted) return;
    final footer = _footer.currentContext?.size?.height;
    if (footer == null) return;
    final pinned = footer <= _height / 2;
    if (pinned != _pinned) setState(() => _pinned = pinned);
  }

  void _remeasure() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => _measure());

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _height = constraints.maxHeight;
      _remeasure();
      final footer = NotificationListener<SizeChangedLayoutNotification>(
        onNotification: (_) {
          _remeasure();
          return true;
        },
        child: SizeChangedLayoutNotifier(
          child: KeyedSubtree(
            key: _footer,
            child: PageBody(child: widget.footer),
          ),
        ),
      );
      // At least the viewport's height, so the plans sit at its foot, and
      // as tall as its content otherwise. No intrinsic sizes: they can
      // come out short and cut the content off.
      final page = LayoutBuilder(
        builder: (context, viewport) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: viewport.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ?widget.stage,
                    PageBody(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: Gap.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: widget.top,
                        ),
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PageBody(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          Gap.md,
                          Gap.sm + Gap.xs,
                          Gap.md,
                          Gap.sm,
                        ),
                        child: widget.bottom,
                      ),
                    ),
                    if (!_pinned) footer,
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      if (!_pinned) return page;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: page),
          // A footer that grows past half the page (plans arriving at a
          // large text size) is clipped for the frame until it is measured
          // at its full height and moves into the page.
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: _height / 2),
            child: UnconstrainedBox(
              constrainedAxis: Axis.horizontal,
              alignment: Alignment.topCenter,
              clipBehavior: Clip.hardEdge,
              child: footer,
            ),
          ),
        ],
      );
    },
  );
}

class _HeaderSkeleton extends StatelessWidget {
  const _HeaderSkeleton();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.fromLTRB(Gap.xs, Gap.xs, Gap.xs, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Gap.sm + Gap.xs,
      children: [
        SkeletonBar(widthFactor: 0.70, height: 22),
        SkeletonBar(widthFactor: 0.60, height: 10),
        SkeletonBar(widthFactor: 0.52, height: 10),
        SkeletonBar(widthFactor: 0.64, height: 10),
      ],
    ),
  );
}

/// The box of a row or a tile: surface in the card border, or a lighter
/// ground in a 2px accent border while [chosen]. A tile carries its tag as
/// a badge on its top edge.
class _PlanBox extends StatelessWidget {
  const _PlanBox({
    required this.plan,
    required this.chosen,
    required this.tile,
    required this.onTap,
  });

  final SubscriptionPlan plan;
  final bool chosen;
  final bool tile;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final style = ForgeStyle.of(context);
    final colors = style.colors;
    final text = Theme.of(context).textTheme;
    final muted = text.labelMedium!.copyWith(
      fontWeight: FontWeight.w400,
      color: colors.inkMuted,
    );
    final detail = plan.detail;
    final tag = plan.tag;
    final offer = plan.offer;
    final box = Container(
      padding: const EdgeInsets.all(Gap.sm + Gap.xs),
      decoration: BoxDecoration(
        color: chosen
            ? Color.lerp(colors.surface, colors.ground, 0.5)
            : colors.surface,
        borderRadius: BorderRadius.circular(style.radii.lg),
        border: chosen
            ? Border.all(color: colors.accent, width: 2)
            : style.cardBorder == 0
            ? null
            : Border.all(color: colors.line, width: style.cardBorder),
      ),
      child: tile
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(plan.name, style: text.titleMedium),
                Text(
                  plan.price,
                  style: text.titleLarge!.copyWith(
                    fontSize: 19,
                    height: 24 / 19,
                    color: colors.ink,
                  ),
                ),
                if (detail != null) Text(detail, style: muted),
                if (offer != null) ...[
                  const SizedBox(height: 2),
                  ForgeTag(offer, kind: ForgeTagKind.record),
                ],
              ],
            )
          : Row(
              spacing: Gap.sm + Gap.xs,
              children: [
                RadioMark(selected: chosen),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      // Large text wraps the tag under the name.
                      Wrap(
                        spacing: Gap.sm,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(plan.name, style: text.titleMedium),
                          if (tag != null)
                            ForgeTag(tag, kind: ForgeTagKind.record),
                        ],
                      ),
                      if (detail != null) Text(detail, style: muted),
                      if (offer != null) ...[
                        const SizedBox(height: 2),
                        ForgeTag(offer, kind: ForgeTagKind.record),
                      ],
                    ],
                  ),
                ),
                // At the row's end; large text wraps the price before the
                // plan's name.
                Flexible(
                  child: Text(
                    plan.price,
                    textAlign: TextAlign.end,
                    style: style.data.copyWith(
                      fontSize: 17,
                      height: 22 / 17,
                      color: colors.ink,
                    ),
                  ),
                ),
              ],
            ),
    );
    return MergeSemantics(
      child: Semantics(
        button: onTap != null,
        selected: chosen,
        inMutuallyExclusiveGroup: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: tile && tag != null
              ? Stack(
                  fit: StackFit.passthrough,
                  clipBehavior: Clip.none,
                  children: [
                    box,
                    PositionedDirectional(
                      top: -_Badge.height / 2,
                      end: Gap.sm + 2,
                      child: _Badge(tag),
                    ),
                  ],
                )
              : box,
        ),
      ),
    );
  }
}

/// A tile's tag: white on success, straddling the tile's top edge.
class _Badge extends StatelessWidget {
  const _Badge(this.label);

  final String label;

  static const double height = 20;

  @override
  Widget build(BuildContext context) {
    final colors = ForgeStyle.of(context).colors;
    return Container(
      constraints: const BoxConstraints(minHeight: height),
      padding: const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: 3),
      decoration: BoxDecoration(
        color: colors.success,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall!
            .copyWith(fontWeight: FontWeight.w600, color: colors.onAccent),
      ),
    );
  }
}

/// The single layout's plan: the name line, a large price and the
/// detail, in a 1.5px accent outline.
class _SinglePlan extends StatelessWidget {
  const _SinglePlan(this.plan);

  final SubscriptionPlan plan;

  @override
  Widget build(BuildContext context) {
    final style = ForgeStyle.of(context);
    final colors = style.colors;
    final text = Theme.of(context).textTheme;
    final detail = plan.detail;
    final offer = plan.offer;
    return Container(
      padding: const EdgeInsets.all(Gap.sm + Gap.xs),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(style.radii.lg),
        border: Border.all(color: colors.accent, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Gap.xs,
        children: [
          Text(
            plan.name,
            style: text.labelMedium!.copyWith(
              fontWeight: FontWeight.w400,
              color: colors.inkMuted,
            ),
          ),
          Text(plan.price, style: style.dataLg.copyWith(color: colors.ink)),
          if (detail != null) Text(detail, style: text.bodySmall),
          if (offer != null) ForgeTag(offer, kind: ForgeTagKind.record),
        ],
      ),
    );
  }
}

class _PlanSkeleton extends StatelessWidget {
  const _PlanSkeleton({required this.radio});

  final bool radio;

  @override
  Widget build(BuildContext context) {
    final style = ForgeStyle.of(context);
    return Container(
      padding: const EdgeInsets.all(Gap.md),
      decoration: BoxDecoration(
        color: style.colors.surface,
        borderRadius: BorderRadius.circular(style.radii.lg),
        border: Border.all(color: style.colors.line),
      ),
      child: Row(
        spacing: Gap.sm + Gap.xs,
        children: [
          if (radio)
            SkeletonBar(
              width: RadioMark.size,
              height: RadioMark.size,
              radius: style.radii.sm,
            ),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Gap.sm,
              children: [
                SkeletonBar(widthFactor: 0.30, height: 12),
                SkeletonBar(widthFactor: 0.55, height: 10),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The renewal terms: 11px ink-muted, centred.
class _Terms extends StatelessWidget {
  const _Terms(this.terms);

  final String terms;

  @override
  Widget build(BuildContext context) => Text(
    terms,
    textAlign: TextAlign.center,
    style: Theme.of(context).textTheme.labelSmall!.copyWith(
      height: 15 / 11,
      fontWeight: FontWeight.w400,
      color: ForgeStyle.of(context).colors.inkMuted,
    ),
  );
}

/// The card in place of the plans: an icon in a sunken circle, the title
/// and its line (or the one line alone, as the title), and its button.
class _MessageCard extends StatelessWidget {
  const _MessageCard(this.message);

  final SubscriptionMessage message;

  static const double _circle = 44;

  @override
  Widget build(BuildContext context) {
    final colors = ForgeStyle.of(context).colors;
    final text = Theme.of(context).textTheme;
    final (icon, iconColor, variant) = switch (message._kind) {
      _MessageKind.failed => (
        ForgeIcons.cloudOff,
        colors.danger,
        ForgeButtonVariant.outline,
      ),
      _MessageKind.unavailable => (
        ForgeIcons.block,
        colors.danger,
        ForgeButtonVariant.outline,
      ),
      _MessageKind.pending => (
        ForgeIcons.hourglassEmpty,
        colors.inkMuted,
        ForgeButtonVariant.secondary,
      ),
    };
    final title = message.title;
    return CardFrame(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Gap.md,
          vertical: Gap.lg,
        ),
        child: Column(
          spacing: Gap.sm + Gap.xs,
          children: [
            Container(
              width: _circle,
              height: _circle,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.surfaceSunken,
              ),
              child: ForgeIcon(icon, size: 22, color: iconColor),
            ),
            if (title != null)
              Column(
                spacing: Gap.xs,
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: text.titleMedium,
                  ),
                  Text(
                    message.message,
                    textAlign: TextAlign.center,
                    style: text.bodySmall,
                  ),
                ],
              )
            else
              Text(
                message.message,
                textAlign: TextAlign.center,
                style: text.titleMedium,
              ),
            if (message.actionLabel case final label?)
              ForgeButton(
                label: label,
                onPressed: message.onAction,
                variant: variant,
              ),
          ],
        ),
      ),
    );
  }
}
