import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _page(Widget child) =>
    ListView(padding: const EdgeInsets.all(Gap.md), children: [child]);

Widget _chart(BuildContext context) {
  final colors = ForgeStyle.of(context).colors;
  const heights = [0.3, 0.5, 0.4, 0.7, 0.6, 0.9, 0.8];
  return SizedBox(
    height: 120,
    child: Padding(
      padding: const EdgeInsets.all(Gap.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: Gap.sm,
        children: [
          for (final h in heights)
            Expanded(
              child: FractionallySizedBox(
                heightFactor: h,
                child: ColoredBox(color: colors.accent),
              ),
            ),
        ],
      ),
    ),
  );
}

@widgetbook.UseCase(name: 'Locked', type: LockedContent)
Widget lockedContent(BuildContext context) => _page(
  LockedContent(
    locked: true,
    title: 'Item title',
    actionLabel: 'See Premium',
    onAction: () {},
    child: _chart(context),
  ),
);

@widgetbook.UseCase(name: 'Locked with detail', type: LockedContent)
Widget lockedContentWithDetail(BuildContext context) => _page(
  LockedContent(
    locked: true,
    title: 'Item title',
    detail: 'One short line on what unlocking gives.',
    actionLabel: 'See Premium',
    onAction: () {},
    child: _chart(context),
  ),
);

@widgetbook.UseCase(name: 'Unlocked', type: LockedContent)
Widget unlockedContent(BuildContext context) => _page(
  LockedContent(
    locked: context.knobs.boolean(label: 'Locked'),
    title: 'Item title',
    actionLabel: 'See Premium',
    onAction: () {},
    child: _chart(context),
  ),
);
