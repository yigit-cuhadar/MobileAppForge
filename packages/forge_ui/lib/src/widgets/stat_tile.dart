import 'package:material_ui/material_ui.dart';

import '../icons/forge_icon.dart';
import '../icons/forge_icons.dart';
import '../spacing.dart';
import '../theme/forge_palette.dart';
import '../theme/forge_style.dart';
import 'card_frame.dart';
import 'forge_button.dart';
import 'progress.dart';
import 'skeleton.dart';
import 'trend_line.dart';
import 'unit_direction.dart';
import 'unit_figure.dart';

/// A figure in a tile: the SectionCard title row ([title], [detail],
/// and, with [onTap], a chevron: the tile opens its page) with the [figure], its [unit] and
/// either a [caption] or a [change] line under it, an optional [chart] at
/// their right (a [TrendLine], [DayBars]) and an optional bar at the
/// bottom filled to [progress], from 0 to 1. The change line is drawn as
/// in [StatTile.compact].
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required String this.title,
    this.detail,
    this.subtitle,
    this.onTap,
    required String this.figure,
    this.unit,
    this.caption,
    this.change,
    this.changeIsGood,
    this.progress,
    this.chart,
  }) : assert(
         (caption == null) != (change == null),
         'A tile has a caption or a change, not both.',
       ),
       _form = _Form.tile,
       trend = null,
       message = null,
       onRetry = null,
       retryLabel = null,
       actionLabel = null,
       onAction = null;

  /// No title row, just the [figure] with its [unit] and the [caption];
  /// not a tap target.
  const StatTile.figure({
    super.key,
    required String this.figure,
    this.unit,
    required String this.caption,
  }) : subtitle = null,
       _form = _Form.figure,
       chart = null,
       trend = null,
       title = null,
       detail = null,
       onTap = null,
       progress = null,
       change = null,
       changeIsGood = null,
       message = null,
       onRetry = null,
       retryLabel = null,
       actionLabel = null,
       onAction = null;

  /// A small tile: the [label], the [figure] and an optional [change] line
  /// in data, success when it goes the way the app calls good
  /// ([changeIsGood]), danger when not, ink-muted when neither (null).
  const StatTile.compact({
    super.key,
    required String label,
    required String this.figure,
    this.change,
    this.changeIsGood,
  }) : subtitle = null,
       _form = _Form.compact,
       chart = null,
       trend = null,
       title = label,
       detail = null,
       onTap = null,
       unit = null,
       caption = null,
       progress = null,
       message = null,
       onRetry = null,
       retryLabel = null,
       actionLabel = null,
       onAction = null;

  /// Two points in time: the [label], the [change] large and [fromTo]
  /// ("old → new") under it in ink-muted.
  const StatTile.change({
    super.key,
    required String label,
    required String this.change,
    required String fromTo,
  }) : subtitle = null,
       _form = _Form.change,
       chart = null,
       trend = null,
       title = label,
       caption = fromTo,
       detail = null,
       onTap = null,
       figure = null,
       unit = null,
       progress = null,
       changeIsGood = null,
       message = null,
       onRetry = null,
       retryLabel = null,
       actionLabel = null,
       onAction = null;

  /// The figure a page leads with: the [label] over the [figure] and its
  /// [unit] as a [UnitFigure], and at the right a small [TrendLine] of
  /// [trend], oldest first, once it has two values. Not a tap target.
  const StatTile.lead({
    super.key,
    required String label,
    required String this.figure,
    required String this.unit,
    required List<double> this.trend,
  }) : subtitle = null,
       _form = _Form.lead,
       chart = null,
       title = label,
       detail = null,
       onTap = null,
       caption = null,
       progress = null,
       change = null,
       changeIsGood = null,
       message = null,
       onRetry = null,
       retryLabel = null,
       actionLabel = null,
       onAction = null;

  /// A small fact: the [label] over the [value] on one line, scaled down
  /// rather than wrapped. Side by side in a row, facts stretch to the
  /// tallest. Not a tap target.
  const StatTile.fact({super.key, required String label, required String value})
    : subtitle = null,
      _form = _Form.fact,
      chart = null,
      trend = null,
      title = label,
      figure = value,
      detail = null,
      onTap = null,
      unit = null,
      caption = null,
      progress = null,
      change = null,
      changeIsGood = null,
      message = null,
      onRetry = null,
      retryLabel = null,
      actionLabel = null,
      onAction = null;

  /// A [StatTile.compact] loading: two shimmering bars.
  const StatTile.compactLoading({super.key})
    : subtitle = null,
      _form = _Form.compactLoading,
      chart = null,
      trend = null,
      title = null,
      detail = null,
      onTap = null,
      figure = null,
      unit = null,
      caption = null,
      progress = null,
      change = null,
      changeIsGood = null,
      message = null,
      onRetry = null,
      retryLabel = null,
      actionLabel = null,
      onAction = null;

  /// A [StatTile.change] loading: two shimmering bars.
  const StatTile.changeLoading({super.key})
    : subtitle = null,
      _form = _Form.changeLoading,
      chart = null,
      trend = null,
      title = null,
      detail = null,
      onTap = null,
      figure = null,
      unit = null,
      caption = null,
      progress = null,
      change = null,
      changeIsGood = null,
      message = null,
      onRetry = null,
      retryLabel = null,
      actionLabel = null,
      onAction = null;

  /// The title row stays; the figure and caption shimmer.
  const StatTile.loading({
    super.key,
    required String this.title,
    this.detail,
    required VoidCallback this.onTap,
  }) : subtitle = null,
       _form = _Form.loading,
       chart = null,
       trend = null,
       figure = null,
       unit = null,
       caption = null,
       progress = null,
       change = null,
       changeIsGood = null,
       message = null,
       onRetry = null,
       retryLabel = null,
       actionLabel = null,
       onAction = null;

  /// Nothing yet: one muted [message] under the title, no figure, with an
  /// optional full-width secondary button under it ([actionLabel],
  /// [onAction]) for the way to fill it.
  const StatTile.empty({
    super.key,
    required String this.title,
    this.detail,
    required VoidCallback this.onTap,
    required String this.message,
    this.actionLabel,
    this.onAction,
  }) : assert(
         (actionLabel == null) == (onAction == null),
         'An action needs both its label and its callback.',
       ),
       subtitle = null,
       _form = _Form.empty,
       chart = null,
       trend = null,
       figure = null,
       unit = null,
       caption = null,
       progress = null,
       change = null,
       changeIsGood = null,
       onRetry = null,
       retryLabel = null;

  /// Loading failed: a dash for the figure, the [message] in danger and an
  /// outline Retry.
  const StatTile.error({
    super.key,
    required String this.title,
    this.detail,
    required VoidCallback this.onTap,
    required String this.message,
    required VoidCallback this.onRetry,
    required String this.retryLabel,
  }) : subtitle = null,
       _form = _Form.error,
       chart = null,
       trend = null,
       figure = null,
       unit = null,
       caption = null,
       progress = null,
       change = null,
       changeIsGood = false,
       actionLabel = null,
       onAction = null;

  final String? title;
  final String? detail;

  /// A widget under the title row, above the figure (a line that names
  /// what the tile shows and may change it with its own tap).
  final Widget? subtitle;
  final VoidCallback? onTap;
  final String? figure;
  final String? unit;
  final String? caption;

  /// How far the bar under the caption is filled, from 0 to 1.
  final double? progress;

  /// A small chart at the right of the figure, 140px wide.
  final Widget? chart;

  /// The lead form's line, oldest first.
  final List<double>? trend;

  /// Written with a true minus sign.
  final String? change;
  final bool? changeIsGood;
  final String? message;
  final VoidCallback? onRetry;
  final String? retryLabel;
  final String? actionLabel;
  final VoidCallback? onAction;
  final _Form _form;

  @override
  Widget build(BuildContext context) {
    final style = ForgeStyle.of(context);
    final colors = style.colors;
    final text = Theme.of(context).textTheme;
    final small = text.labelMedium!.copyWith(
      color: colors.inkMuted,
      fontWeight: FontWeight.w400,
    );

    switch (_form) {
      case _Form.compact ||
          _Form.change ||
          _Form.compactLoading ||
          _Form.changeLoading:
        final compact = _form == _Form.compact || _form == _Form.compactLoading;
        final List<Widget> lines;
        if (_form == _Form.compactLoading || _form == _Form.changeLoading) {
          lines = [
            SkeletonBar(widthFactor: compact ? 0.55 : 0.5, height: 8),
            // 7px between the bars, as drawn.
            const SizedBox(height: 3),
            SkeletonBar(widthFactor: compact ? 0.8 : 0.7, height: 14),
          ];
        } else {
          final line = compact ? change : caption;
          lines = [
            Text(
              title!,
              style: text.labelSmall!.copyWith(
                color: colors.inkMuted,
                fontWeight: FontWeight.w400,
              ),
            ),
            Text(
              compact ? figure! : _minus(change!),
              style: text.titleLarge!.copyWith(letterSpacing: -0.34),
            ),
            if (line != null)
              Text(
                compact ? _minus(line) : line,
                style: style.data.copyWith(
                  fontSize: 11,
                  color: compact ? _changeColor(colors) : colors.inkMuted,
                ),
              ),
          ];
        }
        final column = Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Gap.md,
            vertical: Gap.sm,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: lines,
          ),
        );
        if (compact) return CardFrame(child: column);
        return Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(style.radii.md),
            border: Border.all(color: colors.line),
          ),
          child: column,
        );
      case _Form.tile || _Form.figure:
        final figureLines = [
          _figureRow(context, figure!, _figureStyle(text)),
          if (change case final change?)
            Text(
              _minus(change),
              style: style.data.copyWith(
                fontSize: small.fontSize,
                height: small.height,
                color: _changeColor(colors),
              ),
            )
          else
            Text(caption!, style: small),
        ];
        return _frame(
          gap: Gap.xs,
          children: [
            if (_form == _Form.tile) _titleRow(context),
            ?subtitle,
            if (chart case final chart?)
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: Gap.md,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: Gap.xs,
                      children: figureLines,
                    ),
                  ),
                  SizedBox(width: _chartWidth, child: chart),
                ],
              )
            else
              ...figureLines,
            if (progress != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Progress.track(value: progress!),
              ),
          ],
        );
      case _Form.lead:
        final trend = this.trend!;
        return CardFrame(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Gap.md,
              vertical: 14,
            ),
            child: Row(
              spacing: Gap.md,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(title!, style: small),
                      UnitFigure(figure!, unit: unit!),
                    ],
                  ),
                ),
                if (trend.length >= 2)
                  SizedBox(
                    width: _leadTrendWidth,
                    height: _leadTrendHeight,
                    child: TrendLine(values: trend),
                  ),
              ],
            ),
          ),
        );
      case _Form.fact:
        return CardFrame(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Gap.xs,
              children: [
                Text(title!, style: small),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    figure!,
                    maxLines: 1,
                    softWrap: false,
                    style: style.dataLg.copyWith(
                      fontSize: 20,
                      height: 26 / 20,
                      color: colors.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      case _Form.loading:
        return _frame(
          gap: Gap.md,
          children: [
            _titleRow(context),
            const SkeletonBar(widthFactor: 0.5, height: 22),
            const SkeletonBar(widthFactor: 0.7, height: 10),
          ],
        );
      case _Form.empty:
        return _frame(
          gap: Gap.md,
          children: [
            _titleRow(context),
            Text(message!, style: small),
            if (actionLabel case final label?)
              ForgeButton(
                label: label,
                onPressed: onAction,
                variant: ForgeButtonVariant.secondary,
              ),
          ],
        );
      case _Form.error:
        return _frame(
          gap: Gap.xs,
          children: [
            _titleRow(context),
            _figureRow(context, '—', _figureStyle(text, colors.inkSubtle)),
            Text(message!, style: small.copyWith(color: colors.danger)),
            Padding(
              padding: const EdgeInsets.only(top: Gap.xs),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: ForgeButton(
                  label: retryLabel!,
                  onPressed: onRetry,
                  variant: ForgeButtonVariant.outline,
                ),
              ),
            ),
          ],
        );
    }
  }

  static const double _chartWidth = 140;
  static const double _leadTrendWidth = 124;
  static const double _leadTrendHeight = 40;

  static TextStyle _figureStyle(TextTheme text, [Color? color]) =>
      text.headlineSmall!.copyWith(
        fontSize: 24,
        height: 32 / 24,
        letterSpacing: -0.72,
        color: color,
      );

  /// Success when the change goes the way the app calls good, danger when
  /// not, ink-muted when neither.
  Color _changeColor(ForgePalette colors) => switch (changeIsGood) {
    true => colors.success,
    false => colors.danger,
    null => colors.inkMuted,
  };

  /// A hyphen-minus in a change becomes the true minus sign.
  static String _minus(String change) => change.replaceAll('-', '−');

  Widget _frame({required double gap, required List<Widget> children}) {
    final body = Padding(
      padding: const EdgeInsets.all(Gap.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap,
        children: children,
      ),
    );
    return CardFrame(
      child: onTap == null ? body : InkWell(onTap: onTap, child: body),
    );
  }

  Widget _titleRow(BuildContext context) {
    final colors = ForgeStyle.of(context).colors;
    final text = Theme.of(context).textTheme;
    return Row(
      spacing: Gap.xs,
      children: [
        Expanded(child: Text(title!, style: text.titleMedium)),
        if (detail != null)
          Text(
            detail!,
            style: text.labelMedium!.copyWith(
              color: colors.inkMuted,
              fontWeight: FontWeight.w400,
            ),
          ),
        if (onTap != null)
          ForgeIcon(ForgeIcons.chevronRight, size: 16, color: colors.inkMuted),
      ],
    );
  }

  /// The figure, its sign and its unit keep their order in a right-to-left
  /// page ([unitDirection]) and still sit at the page's start.
  Widget _figureRow(BuildContext context, String figure, TextStyle style) {
    final direction = unitDirection(unit ?? '');
    return Row(
      textDirection: direction,
      mainAxisAlignment: direction == Directionality.of(context)
          ? MainAxisAlignment.start
          : MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      spacing: Gap.xs,
      children: [
        Flexible(
          child: Text(figure, style: style, textDirection: direction),
        ),
        if (unit != null)
          Text(unit!, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

enum _Form {
  tile,
  figure,
  lead,
  fact,
  compact,
  change,
  compactLoading,
  changeLoading,
  loading,
  empty,
  error,
}
