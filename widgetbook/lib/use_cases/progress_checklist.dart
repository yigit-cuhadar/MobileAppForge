import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

ProgressChecklist _checklist({Key? key, Duration duration = _duration}) =>
    ProgressChecklist(
      key: key,
      eyebrow: (percent) => 'Preparing your [THING] · $percent%',
      title: 'Matching [ITEMS] to your answers',
      visual: (context, progress) => Center(
        // A stand-in for the app's visual, filling as the work goes on.
        child: Opacity(
          opacity: 0.2 + 0.8 * progress,
          child: ForgeIcon(
            ForgeIcons.person,
            size: 120,
            color: ForgeStyle.of(context).colors.onFeatured,
          ),
        ),
      ),
      items: const [
        (caption: '[FIRST ANSWER]', title: '[WHAT FOLLOWS FROM IT]'),
        (caption: '[SECOND ANSWER]', title: '[WHAT FOLLOWS FROM IT]'),
        (caption: '[THIRD ANSWER]', title: '[WHAT FOLLOWS FROM IT]'),
        (caption: '[FOURTH ANSWER]', title: '[WHAT FOLLOWS FROM IT]'),
      ],
      duration: duration,
      onDone: () {},
    );

const _duration = Duration(seconds: 3);

/// Change the seconds to play it again.
@widgetbook.UseCase(name: 'Preparing', type: ProgressChecklist)
Widget preparingChecklist(BuildContext context) {
  final seconds = context.knobs.int.slider(
    label: 'Seconds',
    initialValue: 3,
    min: 1,
    max: 10,
  );
  return Scaffold(
    body: _checklist(
      key: ValueKey(seconds),
      duration: Duration(seconds: seconds),
    ),
  );
}

/// With animations off every item shows ticked at once.
@widgetbook.UseCase(name: 'Reduced motion', type: ProgressChecklist)
Widget reducedMotionChecklist(BuildContext context) => MediaQuery(
  data: MediaQuery.of(context).copyWith(disableAnimations: true),
  child: Scaffold(body: _checklist()),
);
