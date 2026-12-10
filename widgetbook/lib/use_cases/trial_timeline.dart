import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const trialSteps = [
  TrialStep(
    marker: '1',
    title: 'Today',
    detail: 'Every Premium feature unlocks.',
    done: true,
  ),
  TrialStep(
    marker: '5',
    title: 'Day 5',
    detail: 'A reminder before the trial ends.',
  ),
  TrialStep(
    marker: '7',
    title: 'Day 7',
    detail: '[PRICE] is charged. Cancel anytime before.',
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
