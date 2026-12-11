import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(name: 'Three steps', type: NumberedSteps)
Widget numberedSteps(BuildContext context) => ListView(
  padding: const EdgeInsets.all(Gap.md),
  children: const [
    NumberedSteps([
      (title: '[STEP ONE]', detail: '[WHAT THE USER DOES]'),
      (title: '[STEP TWO]', detail: '[WHAT THE APP DOES]'),
      (title: '[STEP THREE]', detail: '[WHAT THE USER SEES]'),
    ]),
  ],
);
