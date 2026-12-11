import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:material_ui/material_ui.dart';

Future<void> pumpComponent(WidgetTester tester, Widget child) =>
    tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: Scaffold(body: child),
      ),
    );

void main() {
  Future<void> pumpPage(WidgetTester tester, Widget page) =>
      tester.pumpWidget(MaterialApp(theme: ForgeTheme.light(), home: page));

  testWidgets('progress up to the question, Back and Continue', (tester) async {
    var back = 0;
    var next = 0;
    await pumpPage(
      tester,
      OnboardingQuestion(
        step: 0,
        count: 9,
        onBack: () => back++,
        backLabel: 'Back',
        counterLabel: '1 / 9',
        body: const OnboardingQuestionBody(
          title: "Which one fits you?",
          info: 'It shapes what comes next.',
          answer: SizedBox(height: 100),
        ),
        actionLabel: 'Continue',
        onAction: () => next++,
      ),
    );

    final progress = tester.widget<StepProgress>(find.byType(StepProgress));
    expect((progress.count, progress.current), (9, 1));
    expect(find.text('It shapes what comes next.'), findsOneWidget);
    expect(find.text('1 / 9'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.tap(find.text('Continue'));
    expect((back, next), (1, 1));
  });

  testWidgets('Continue waits for an answer', (tester) async {
    await pumpPage(
      tester,
      const OnboardingQuestion(
        step: 2,
        count: 9,
        onBack: null,
        backLabel: 'Back',
        counterLabel: '3 / 9',
        body: OnboardingQuestionBody(title: 'Q', answer: SizedBox()),
        actionLabel: 'Continue',
        onAction: null,
      ),
    );

    final button = tester.widget<ForgeButton>(find.byType(ForgeButton));
    expect(button.onPressed, isNull);
    expect(button.size, ForgeButtonSize.large);
  });

  testWidgets('a choice answers with its value; one not enabled takes no tap', (
    tester,
  ) async {
    final picked = <String>[];
    await pumpComponent(
      tester,
      OnboardingChoices<String>(
        values: const ['first', 'second', 'locked'],
        selected: 'first',
        title: (value) => value.toUpperCase(),
        subtitle: (value) => value == 'first' ? 'A line under it' : null,
        icon: (value) => value == 'first' ? ForgeIcons.star : null,
        enabled: (value) => value != 'locked',
        onChanged: picked.add,
      ),
    );

    expect(find.text('A line under it'), findsOneWidget);
    final grid = tester.widget<ChoiceGrid>(find.byType(ChoiceGrid));
    expect(grid.form, ChoiceListForm.outlined);
    expect(grid.selected, 0);
    expect(grid.options.map((option) => option.enabled), [true, true, false]);
    expect(grid.options.map((option) => option.icon), [
      ForgeIcons.star,
      null,
      null,
    ]);
    await tester.tap(find.text('SECOND'));
    await tester.tap(find.text('LOCKED'));
    expect(picked, ['second']);
  });
  testWidgets('null can be an answer; no answer selects no row', (
    tester,
  ) async {
    Widget choices(String? selected) => OnboardingChoices<String?>(
      values: const [null, 'one'],
      selected: selected,
      title: (value) => value ?? 'none',
      onChanged: (_) {},
    );

    await pumpComponent(tester, choices(null));
    expect(tester.widget<ChoiceGrid>(find.byType(ChoiceGrid)).selected, 0);

    await pumpComponent(
      tester,
      OnboardingChoices<String>(
        values: const ['one'],
        selected: null,
        title: (value) => value,
        onChanged: (_) {},
      ),
    );
    expect(tester.widget<ChoiceGrid>(find.byType(ChoiceGrid)).selected, isNull);
  });

  testWidgets('a short answer sits right under the title', (tester) async {
    await pumpComponent(
      tester,
      const OnboardingQuestionBody(
        title: 'Q',
        answer: SizedBox(height: 40, key: ValueKey('answer')),
      ),
    );
    final title = tester.getRect(find.text('Q'));
    final answer = tester.getRect(find.byKey(const ValueKey('answer')));
    expect(answer.top - title.bottom, lessThanOrEqualTo(Gap.md));
  });

  testWidgets('without scrolling the answer sits at the bottom', (
    tester,
  ) async {
    await pumpComponent(
      tester,
      const OnboardingQuestionBody(
        title: 'Q',
        scrolls: false,
        answer: SizedBox(height: 40, key: ValueKey('answer')),
      ),
    );
    final answer = tester.getRect(find.byKey(const ValueKey('answer')));
    expect(answer.bottom, tester.getSize(find.byType(Scaffold)).height);
  });

  testWidgets('staged: the top part sits on the stage and still works', (
    tester,
  ) async {
    var back = 0;
    var next = 0;
    await pumpPage(
      tester,
      OnboardingQuestion.staged(
        step: 1,
        count: 9,
        onBack: () => back++,
        backLabel: 'Back',
        counterLabel: '2 / 9',
        slide: const IntroSlide(
          visual: SizedBox(),
          answer: 'You said: [ANSWER]',
          title: '[TITLE]',
          body: '[BODY]',
        ),
        actionLabel: 'Continue',
        onAction: () => next++,
      ),
    );

    final stage = find.byType(HeroStage);
    for (final part in [find.byType(StepProgress), find.text('2 / 9')]) {
      expect(find.descendant(of: stage, matching: part), findsOneWidget);
    }
    expect(
      tester.widget<StepProgress>(find.byType(StepProgress)).onFeatured,
      isTrue,
    );
    expect(find.text('[TITLE]'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.tap(find.text('Continue'));
    expect((back, next), (1, 1));
  });

  testWidgets('staged lays out at 3x text', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        builder: (context, page) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(3)),
          child: page!,
        ),
        home: OnboardingQuestion.staged(
          step: 1,
          count: 9,
          onBack: () {},
          backLabel: 'Back',
          counterLabel: '2 / 9',
          slide: const IntroSlide(
            visual: SizedBox(),
            answer: 'You said: [A LONG ANSWER THE USER GAVE]',
            title: '[A TITLE THAT WRAPS]',
            steps: [
              (title: '[STEP ONE]', detail: '[WHAT HAPPENS]'),
              (title: '[STEP TWO]', detail: '[WHAT HAPPENS NEXT]'),
            ],
          ),
          actionLabel: 'Continue',
          onAction: () {},
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
