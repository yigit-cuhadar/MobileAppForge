import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

/// Tiles two to a row, as the card draws them.
Widget _grid(List<Widget> tiles) => ListView(
  padding: const EdgeInsets.all(Gap.md),
  children: [
    for (var i = 0; i < tiles.length; i += 2) ...[
      if (i > 0) const SizedBox(height: Gap.sm),
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Gap.sm,
          children: [
            Expanded(child: tiles[i]),
            Expanded(
              child: i + 1 < tiles.length
                  ? tiles[i + 1]
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    ],
  ],
);

@widgetbook.UseCase(name: 'Tile', type: StatTile)
Widget tileStatTile(BuildContext context) => _grid([
  StatTile(
    title: context.knobs.string(label: 'Title', initialValue: 'Metric A'),
    detail: 'This week',
    onTap: () {},
    figure: '95',
    unit: 'min',
    caption: '3 entries',
  ),
  StatTile(
    title: 'Metric B',
    detail: 'Today',
    onTap: () {},
    figure: '640',
    caption: 'of 1,000',
    progress: 0.64,
  ),
]);

@widgetbook.UseCase(name: 'Tile with a change', type: StatTile)
Widget changeLineStatTile(BuildContext context) => _grid([
  StatTile(
    title: 'Metric A',
    detail: '[DETAIL]',
    onTap: () {},
    figure: '138.5',
    unit: '[UNIT]',
    change: '+5 [UNIT] in 4 weeks',
    changeIsGood: true,
  ),
  StatTile(
    title: 'Metric B',
    detail: '[DETAIL]',
    onTap: () {},
    figure: '92.5',
    unit: '[UNIT]',
    change: '-2.5 [UNIT] in 3 weeks',
    changeIsGood: false,
  ),
]);

@widgetbook.UseCase(name: 'Tile with a chart', type: StatTile)
Widget chartStatTile(BuildContext context) => ListView(
  padding: const EdgeInsets.all(Gap.md),
  children: [
    StatTile(
      title: 'Metric A',
      detail: '[DETAIL]',
      onTap: () {},
      figure: '133.5',
      unit: '[UNIT]',
      change: '+3 [UNIT] in 8 weeks',
      changeIsGood: true,
      chart: const TrendLine(
        values: [118, 119, 120, 119.5, 124, 126, 125.5, 130, 133.5],
      ),
    ),
    const SizedBox(height: Gap.sm),
    StatTile(
      title: 'Metric B',
      detail: '[DETAIL]',
      onTap: () {},
      figure: '8.4',
      unit: '[UNIT]',
      caption: '2 entries · 74 min',
      chart: DayBars(
        days: [
          for (final (i, label) in ['M', 'T', 'W', 'T', 'F', 'S', 'S'].indexed)
            (label: label, value: const <double>[0, 44, 0, 0, 30, 0, 0][i]),
        ],
        color: ForgeStyle.of(context).colors.accent,
        semanticLabel: '[VALUE] per day',
      ),
    ),
  ],
);

@widgetbook.UseCase(name: 'Compact', type: StatTile)
Widget compactStatTile(BuildContext context) => _grid(const [
  StatTile.compact(
    label: 'Value A',
    figure: '82.4 [UNIT]',
    change: '-1.7',
    changeIsGood: true,
  ),
  StatTile.compact(
    label: 'Value B',
    figure: '88.5 [UNIT]',
    change: '-3.5',
    changeIsGood: true,
  ),
  StatTile.compact(
    label: 'Value C',
    figure: '105 [UNIT]',
    change: '+1.0',
    changeIsGood: false,
  ),
  StatTile.compact(
    label: 'Value D',
    figure: '12,400 [UNIT]',
    change: '+6%',
    changeIsGood: true,
  ),
]);

@widgetbook.UseCase(name: 'Compact neutral change', type: StatTile)
Widget compactNeutralStatTile(BuildContext context) => _grid(const [
  StatTile.compact(label: 'Value A', figure: '82.4 [UNIT]', change: '-1.7'),
  StatTile.compact(label: 'Value B', figure: '19.5 [UNIT]', change: '+0.3'),
]);

@widgetbook.UseCase(name: 'Compact without change', type: StatTile)
Widget compactPlainStatTile(BuildContext context) => _grid(const [
  StatTile.compact(label: 'Value A', figure: '82.4 [UNIT]'),
  StatTile.compact(label: 'Value B', figure: '—'),
]);

@widgetbook.UseCase(name: 'Compact and change loading', type: StatTile)
Widget compactLoadingStatTile(BuildContext context) => _grid(const [
  StatTile.compactLoading(),
  StatTile.compactLoading(),
  StatTile.changeLoading(),
  StatTile.changeLoading(),
]);

@widgetbook.UseCase(name: 'Change', type: StatTile)
Widget changeStatTile(BuildContext context) => _grid(const [
  StatTile.change(
    label: 'Value A',
    change: '-1.7',
    fromTo: '84.1 → 82.4 [UNIT]',
  ),
  StatTile.change(label: 'Value B', change: '-3.5', fromTo: '92 → 88.5 [UNIT]'),
]);

@widgetbook.UseCase(name: 'Figure only', type: StatTile)
Widget figureStatTile(BuildContext context) => _grid(const [
  StatTile.figure(figure: '5.2', unit: '[UNIT]', caption: '[DETAIL]'),
  StatTile.figure(figure: '38', unit: '[UNIT]', caption: '[DETAIL]'),
]);

@widgetbook.UseCase(name: 'Loading', type: StatTile)
Widget loadingStatTile(BuildContext context) => _grid([
  StatTile.loading(title: 'Metric A', detail: 'This week', onTap: () {}),
  StatTile.loading(title: 'Metric B', detail: 'Today', onTap: () {}),
]);

@widgetbook.UseCase(name: 'Empty', type: StatTile)
Widget emptyStatTile(BuildContext context) => _grid([
  StatTile.empty(
    title: 'Metric A',
    detail: 'This week',
    onTap: () {},
    message: 'Nothing yet',
  ),
  StatTile.empty(
    title: 'Metric B',
    detail: 'Today',
    onTap: () {},
    message: 'Connect a source',
  ),
]);

@widgetbook.UseCase(name: 'Empty with an action', type: StatTile)
Widget emptyActionStatTile(BuildContext context) => _grid([
  StatTile.empty(
    title: 'Metric A',
    detail: 'This week',
    onTap: () {},
    message: 'Nothing this week.',
    actionLabel: 'Add [ITEM]',
    onAction: () {},
  ),
]);

@widgetbook.UseCase(name: 'Error', type: StatTile)
Widget errorStatTile(BuildContext context) => _grid([
  StatTile.error(
    title: 'Metric A',
    detail: 'This week',
    onTap: () {},
    message: "Couldn't load",
    onRetry: () {},
    retryLabel: 'Retry',
  ),
]);

@widgetbook.UseCase(name: 'Tile with a subtitle', type: StatTile)
Widget subtitleStatTile(BuildContext context) => _grid([
  StatTile(
    title: 'Metric A',
    subtitle: InkWell(
      onTap: () {},
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Gap.sm),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: Gap.xs,
          children: [
            Text(
              'Item A',
              style: Theme.of(context).textTheme.bodyMedium!
                  .copyWith(fontWeight: FontWeight.w500),
            ),
            const ForgeIcon(ForgeIcons.expandMore, size: 16),
          ],
        ),
      ),
    ),
    onTap: () {},
    figure: '104',
    unit: '[UNIT]',
    change: '+3 in 2 weeks',
    changeIsGood: true,
  ),
]);

@widgetbook.UseCase(name: 'Lead with a trend', type: StatTile)
Widget leadStatTile(BuildContext context) => ListView(
  padding: const EdgeInsets.all(Gap.md),
  children: [
    StatTile.lead(
      label: context.knobs.string(label: 'Label', initialValue: 'Metric A'),
      figure: context.knobs.string(label: 'Figure', initialValue: '104'),
      unit: '[UNIT]',
      trend: const [92, 96, 95, 100, 104],
    ),
    const SizedBox(height: Gap.sm),
    const StatTile.lead(
      label: 'Metric B',
      figure: '88',
      unit: '[UNIT]',
      trend: [88],
    ),
  ],
);

@widgetbook.UseCase(name: 'Facts', type: StatTile)
Widget factStatTile(BuildContext context) => _grid([
  StatTile.fact(
    label: context.knobs.string(label: 'Label', initialValue: 'Value A'),
    value: context.knobs.string(label: 'Value', initialValue: '100 [UNIT] × 5'),
  ),
  const StatTile.fact(label: 'Value B', value: '120 [UNIT]'),
]);
