import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

IntroSlide _slide(BuildContext context, ForgeIconData icon, String n) =>
    IntroSlide(
      visual: Padding(
        padding: const EdgeInsets.all(Gap.xl),
        child: ForgeIcon(
          icon,
          size: 96,
          color: ForgeStyle.of(context).colors.ink,
        ),
      ),
      title: '[FEATURE $n]',
      body: '[WHAT IT DOES FOR THE USER, IN ONE OR TWO SENTENCES.]',
    );

@widgetbook.UseCase(name: 'Three slides', type: IntroCarousel)
Widget introCarousel(BuildContext context) => IntroCarousel(
  top: context.knobs.boolean(label: 'Step progress', initialValue: true)
      ? const StepProgress(count: 9, current: 7)
      : null,
  slides: [
    _slide(context, ForgeIcons.star, 'ONE'),
    _slide(context, ForgeIcons.description, 'TWO'),
    _slide(context, ForgeIcons.timer, 'THREE'),
  ],
  nextLabel: 'Next',
  doneLabel: 'Continue',
  onDone: () {},
);

/// One slide: no page dots, and the button is done at once.
@widgetbook.UseCase(name: 'One slide', type: IntroCarousel)
Widget introCarouselSingle(BuildContext context) => IntroCarousel(
  slides: [_slide(context, ForgeIcons.star, 'ONE')],
  nextLabel: 'Next',
  doneLabel: 'Continue',
  onDone: () {},
);

/// A slide on its own, as a page between questions: text at the leading
/// edge.
@widgetbook.UseCase(name: 'On its own', type: IntroSlide)
Widget introSlideAlone(BuildContext context) =>
    _slide(context, ForgeIcons.star, 'ONE');
