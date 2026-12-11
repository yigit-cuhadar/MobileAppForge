import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(name: 'Two plans', type: PlanComparison)
Widget planComparison(BuildContext context) => ListView(
  padding: const EdgeInsets.all(Gap.md),
  children: const [
    PlanComparison(
      first: '[FREE]',
      second: '[PREMIUM]',
      features: [
        (label: '[FEATURE ONE]', first: true, second: true),
        (label: '[FEATURE TWO]', first: true, second: true),
        (label: '[FEATURE THREE]', first: false, second: true),
        (label: '[FEATURE FOUR]', first: false, second: true),
      ],
      yesLabel: 'yes',
      noLabel: 'no',
    ),
  ],
);
