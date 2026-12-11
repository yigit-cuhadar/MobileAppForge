import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

/// A stand-in for the app's visual on the stage.
class StageVisual extends StatelessWidget {
  const StageVisual({super.key});

  @override
  Widget build(BuildContext context) => const Stack(
    children: [
      Positioned(
        left: Gap.xs,
        right: Gap.xs,
        top: Gap.md,
        child: SurfaceCard(
          child: Padding(
            padding: EdgeInsets.all(Gap.md),
            child: Text('[A REAL PART OF THE APP]'),
          ),
        ),
      ),
      Positioned(
        left: Gap.md,
        bottom: Gap.lg,
        child: StageNote(caption: '[CAPTION]', text: '[SHORT VALUE]'),
      ),
    ],
  );
}

IntroSlide _slide(String n) => IntroSlide(
  visual: const StageVisual(),
  title: '[FEATURE $n]',
  body: '[WHAT IT DOES FOR THE USER, IN ONE OR TWO SENTENCES.]',
);

@widgetbook.UseCase(name: 'Three slides', type: IntroCarousel)
Widget introCarousel(BuildContext context) => Scaffold(
  body: IntroCarousel(
    slides: [_slide('ONE'), _slide('TWO'), _slide('THREE')],
    nextLabel: 'Next',
    doneLabel: 'Continue',
    onDone: () {},
  ),
);

/// One slide: no page dots, and the button is done at once.
@widgetbook.UseCase(name: 'One slide', type: IntroCarousel)
Widget introCarouselSingle(BuildContext context) => Scaffold(
  body: IntroCarousel(
    slides: [_slide('ONE')],
    nextLabel: 'Next',
    doneLabel: 'Continue',
    onDone: () {},
  ),
);

/// A slide answering the user: their answer in a chip, then the body.
@widgetbook.UseCase(name: 'Answer and body', type: IntroSlide)
Widget introSlideAnswer(BuildContext context) => const Scaffold(
  body: IntroSlide(
    visual: StageVisual(),
    answer: 'You said: [ANSWER]',
    title: '[WHAT CHANGES FOR THE USER]',
    body: '[HOW THE APP DOES IT, IN ONE OR TWO SENTENCES.]',
  ),
);

/// How it works, in numbered steps.
@widgetbook.UseCase(name: 'Answer and steps', type: IntroSlide)
Widget introSlideSteps(BuildContext context) => const Scaffold(
  body: IntroSlide(
    visual: StageVisual(),
    answer: 'You said: [ANSWER]',
    title: '[HOW IT WORKS]',
    steps: [
      (title: '[STEP ONE]', detail: '[WHAT THE USER DOES]'),
      (title: '[STEP TWO]', detail: '[WHAT THE APP DOES]'),
      (title: '[STEP THREE]', detail: '[WHAT THE USER SEES]'),
    ],
  ),
);
