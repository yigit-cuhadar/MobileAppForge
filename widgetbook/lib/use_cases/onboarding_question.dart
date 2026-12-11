import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

import 'intro_carousel.dart';

OnboardingQuestion _question({
  required int step,
  required int count,
  required Widget body,
  VoidCallback? onAction,
}) => OnboardingQuestion(
  step: step,
  count: count,
  onBack: () {},
  backLabel: 'Back',
  counterLabel: '${step + 1} / $count',
  body: body,
  actionLabel: 'Continue',
  onAction: onAction,
);

@widgetbook.UseCase(name: 'Choice question', type: OnboardingQuestion)
Widget choiceOnboardingQuestion(BuildContext context) => const _Choice();

/// A page between questions: the top part on the stage, the user's answer
/// in a chip, then the body or numbered steps.
@widgetbook.UseCase(name: 'Info page', type: OnboardingQuestion)
Widget stagedOnboardingQuestion(BuildContext context) {
  final steps = context.knobs.boolean(label: 'Steps');
  return OnboardingQuestion.staged(
    step: 1,
    count: 9,
    onBack: () {},
    backLabel: 'Back',
    counterLabel: '2 / 9',
    slide: IntroSlide(
      visual: const StageVisual(),
      answer: 'You said: [ANSWER]',
      title: '[WHAT CHANGES FOR THE USER]',
      body: steps ? null : '[HOW THE APP DOES IT, IN ONE OR TWO SENTENCES.]',
      steps: steps
          ? const [
              (title: '[STEP ONE]', detail: '[WHAT THE USER DOES]'),
              (title: '[STEP TWO]', detail: '[WHAT THE APP DOES]'),
              (title: '[STEP THREE]', detail: '[WHAT THE USER SEES]'),
            ]
          : null,
    ),
    actionLabel: 'Continue',
    onAction: () {},
  );
}

@widgetbook.UseCase(name: 'Number question', type: OnboardingQuestion)
Widget numberOnboardingQuestion(BuildContext context) => const _Number();

@widgetbook.UseCase(name: 'With eyebrow', type: OnboardingQuestion)
Widget eyebrowOnboardingQuestion(BuildContext context) => _question(
  step: 3,
  count: 9,
  onAction: () {},
  body: OnboardingQuestionBody(
    eyebrow: '[FLOW NAME]',
    title: 'A question or a step',
    answer: OnboardingChoices<int>(
      values: const [1, 2, 3, 4, 5],
      selected: 3,
      title: (i) => 'Option $i',
      onChanged: (_) {},
    ),
  ),
);

@widgetbook.UseCase(name: 'Answer filling the page', type: OnboardingQuestion)
Widget filledOnboardingQuestion(BuildContext context) => _question(
  step: 2,
  count: 6,
  onAction: () {},
  body: const OnboardingQuestionBody.filled(
    eyebrow: '[FLOW NAME]',
    title: 'A question or a step',
    info: 'A secondary line',
    answer: SurfaceCard(child: Center(child: Text('[ANSWER]'))),
  ),
);

@widgetbook.UseCase(name: 'Recommended choice', type: OnboardingQuestion)
Widget recommendedOnboardingQuestion(BuildContext context) =>
    const _Recommended();

@widgetbook.UseCase(name: 'Loading', type: OnboardingQuestion)
Widget loadingOnboardingQuestion(BuildContext context) => OnboardingQuestion(
  step: 8,
  count: 9,
  onBack: () {},
  backLabel: 'Back',
  counterLabel: '9 / 9',
  body: OnboardingQuestionBody(
    title: 'A question or a step',
    answer: OnboardingChoices<int>(
      values: const [1, 2, 3],
      selected: 1,
      title: (i) => 'Option $i',
      onChanged: (_) {},
    ),
  ),
  actionLabel: 'Finish',
  onAction: () {},
  loading: true,
);

class _Choice extends StatefulWidget {
  const _Choice();

  @override
  State<_Choice> createState() => _ChoiceState();
}

class _ChoiceState extends State<_Choice> {
  int? _picked = 1;

  @override
  Widget build(BuildContext context) => _question(
    step: context.knobs.int.slider(label: 'Step', initialValue: 0, max: 8),
    count: 9,
    onAction: _picked == null ? null : () {},
    body: OnboardingQuestionBody(
      title: 'A question or a step',
      info: 'A secondary line',
      answer: OnboardingChoices<int>(
        values: const [1, 2, 3, 4],
        selected: _picked,
        title: (i) => 'Option $i',
        subtitle: (_) => '[HINT]',
        icon: (i) => const [
          ForgeIcons.trendingUp,
          ForgeIcons.star,
          ForgeIcons.timer,
          ForgeIcons.person,
        ][i - 1],
        onChanged: (i) => setState(() => _picked = i),
      ),
    ),
  );
}

class _Recommended extends StatefulWidget {
  const _Recommended();

  @override
  State<_Recommended> createState() => _RecommendedState();
}

class _RecommendedState extends State<_Recommended> {
  int? _picked;

  @override
  Widget build(BuildContext context) => _question(
    step: 2,
    count: 9,
    onAction: _picked == null ? null : () {},
    body: OnboardingQuestionBody(
      title: 'A question or a step',
      info: 'A secondary line',
      answer: OnboardingChoices<int>(
        values: const [1, 2, 3, 4, 5],
        selected: _picked,
        title: (i) => 'Option $i',
        tag: (i) => i == 2 ? 'Recommended' : null,
        enabled: (i) => i != 5,
        onChanged: (i) => setState(() => _picked = i),
      ),
    ),
  );
}

class _Number extends StatefulWidget {
  const _Number();

  @override
  State<_Number> createState() => _NumberState();
}

class _NumberState extends State<_Number> {
  double _value = 50;

  @override
  Widget build(BuildContext context) => _question(
    step: 6,
    count: 9,
    onAction: () {},
    body: OnboardingQuestionBody(
      title: 'A question or a step',
      info: 'A secondary line',
      scrolls: false,
      answer: NumberPicker.ruler(
        label: 'Label',
        unit: 'kg',
        min: 0,
        max: 100,
        step: 1,
        value: _value,
        onChanged: (value) => setState(() => _value = value),
        onValueTap: () {},
      ),
    ),
  );
}
