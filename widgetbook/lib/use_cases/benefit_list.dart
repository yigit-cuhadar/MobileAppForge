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

@widgetbook.UseCase(name: 'Described', type: BenefitList)
Widget describedBenefits(BuildContext context) => _page(
  const BenefitList.described([
    (
      icon: ForgeIcons.star,
      title: '[PREMIUM FEATURE ONE]',
      detail: '[WHAT IT DOES, IN ONE LINE]',
    ),
    (
      icon: ForgeIcons.description,
      title: '[PREMIUM FEATURE TWO]',
      detail: '[WHAT IT DOES, IN ONE LINE]',
    ),
  ]),
);

@widgetbook.UseCase(name: 'Described, title only', type: BenefitList)
Widget describedTitleOnlyBenefits(BuildContext context) => _page(
  const BenefitList.described([
    (icon: ForgeIcons.star, title: '[PREMIUM FEATURE ONE]', detail: null),
    (
      icon: ForgeIcons.description,
      title: '[PREMIUM FEATURE TWO]',
      detail: null,
    ),
    (icon: ForgeIcons.check, title: '[PREMIUM FEATURE THREE]', detail: null),
  ]),
);
