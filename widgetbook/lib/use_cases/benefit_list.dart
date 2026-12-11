import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _page(Widget child) => ListView(
  padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.md),
  children: [child],
);

@widgetbook.UseCase(name: 'Numbered', type: BenefitList)
Widget numberedBenefits(BuildContext context) => _page(
  const BenefitList.numbered([
    '[BENEFIT ONE]',
    '[BENEFIT TWO]',
    '[BENEFIT THREE]',
  ]),
);

@widgetbook.UseCase(name: 'Numbered, danger', type: BenefitList)
Widget dangerBenefits(BuildContext context) => _page(
  BenefitList.numbered(
    const ['[ITEM ONE]', '[ITEM TWO]', '[ITEM THREE]'],
    danger: true,
    trailing: {
      0: ForgeIconButton(
        icon: ForgeIcons.playArrow,
        label: 'Play',
        variant: ForgeIconButtonVariant.ink,
        fill: ForgeIconButtonFill.sunken,
        onPressed: () {},
      ),
    },
  ),
);

@widgetbook.UseCase(name: 'Checked', type: BenefitList)
Widget checkedBenefits(BuildContext context) => _page(
  const BenefitList.checked([
    '[PREMIUM FEATURE ONE]',
    '[PREMIUM FEATURE TWO]',
    '[PREMIUM FEATURE THREE]',
  ]),
);

/// A paywall's benefits: each a picture tile, the first tagged with the
/// user's answer.
@widgetbook.UseCase(name: 'Pictured', type: BenefitList)
Widget picturedBenefits(BuildContext context) => _page(
  BenefitList.pictured([
    (
      picture: _picture(context, ForgeIcons.showChart),
      title: '[PREMIUM FEATURE ONE]',
      detail: '[WHAT IT DOES, IN ONE LINE]',
      tag: 'You said: [ANSWER]',
    ),
    (
      picture: _picture(context, ForgeIcons.trendingUp),
      title: '[PREMIUM FEATURE TWO]',
      detail: '[WHAT IT DOES, IN ONE LINE]',
      tag: null,
    ),
    (
      picture: _picture(context, ForgeIcons.timer),
      title: '[PREMIUM FEATURE THREE]',
      detail: '[WHAT IT DOES, IN ONE LINE]',
      tag: null,
    ),
  ]),
);

/// A stand-in for the app's picture.
Widget _picture(BuildContext context, ForgeIconData icon) =>
    ForgeIcon(icon, size: 28, color: ForgeStyle.of(context).colors.accent);
