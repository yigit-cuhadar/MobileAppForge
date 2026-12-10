import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

ProgressChecklist _checklist({Key? key, Duration duration = _duration}) =>
    ProgressChecklist(
      key: key,
      title: 'Preparing your [THING]',
      items: const [
        '[FIRST ANSWER] noted',
        '[SECOND ANSWER] noted',
        '[THIRD ANSWER] noted',
        'Choosing your [THING]',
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
  return _checklist(
    key: ValueKey(seconds),
    duration: Duration(seconds: seconds),
  );
}

/// With animations off every item shows ticked at once.
@widgetbook.UseCase(name: 'Reduced motion', type: ProgressChecklist)
Widget reducedMotionChecklist(BuildContext context) => MediaQuery(
  data: MediaQuery.of(context).copyWith(disableAnimations: true),
  child: _checklist(),
);
