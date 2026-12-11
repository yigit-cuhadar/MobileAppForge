import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const trialSteps = [
  TrialStep(icon: ForgeIcons.lockOpen, title: 'Today', detail: 'Full access'),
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

Widget _strip(List<TrialStep> steps) => Padding(
  padding: const EdgeInsets.all(Gap.md),
  child: Align(
    alignment: Alignment.topCenter,
    child: TrialTimeline(steps: steps),
  ),
);

@widgetbook.UseCase(name: 'Two steps', type: TrialTimeline)
Widget twoStepTimeline(BuildContext context) =>
    _strip([trialSteps.first, trialSteps.last]);

/// The reminder between them: a dot on the track.
@widgetbook.UseCase(name: 'Three steps', type: TrialTimeline)
Widget trialTimeline(BuildContext context) => _strip(trialSteps);
