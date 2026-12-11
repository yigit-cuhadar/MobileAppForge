import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const trialSteps = [
  TrialStep(icon: ForgeIcons.lock, title: 'Today', detail: 'Full access'),
  TrialStep(
    icon: ForgeIcons.notifications,
    title: '[REMINDER DATE]',
    detail: 'We remind you',
  ),
  TrialStep(
    icon: ForgeIcons.star,
    title: '[BILLING DATE]',
    detail: '[PRICE] / year',
  ),
];

@widgetbook.UseCase(name: 'Three steps', type: TrialTimeline)
Widget trialTimeline(BuildContext context) => const Padding(
  padding: EdgeInsets.all(Gap.md),
  child: Align(
    alignment: Alignment.topCenter,
    child: TrialTimeline(steps: trialSteps),
  ),
);
