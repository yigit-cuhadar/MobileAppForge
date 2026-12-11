import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

import 'intro_carousel.dart';

/// The stage alone, with a visual and notes on it.
@widgetbook.UseCase(name: 'With a visual', type: HeroStage)
Widget heroStage(BuildContext context) => const Align(
  alignment: Alignment.topCenter,
  child: SizedBox(
    height: 420,
    child: HeroStage(
      child: Padding(padding: EdgeInsets.all(Gap.md), child: StageVisual()),
    ),
  ),
);

@widgetbook.UseCase(name: 'Forms', type: StageNote)
Widget stageNotes(BuildContext context) {
  final colors = ForgeStyle.of(context).colors;
  return ListView(
    children: [
      HeroStage(
        child: Padding(
          padding: const EdgeInsets.all(Gap.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: Gap.md,
            children: [
              const StageNote(text: '[SHORT VALUE]'),
              const StageNote(caption: '[CAPTION]', text: '[SHORT VALUE]'),
              StageNote(
                leading: ForgeIcon(
                  ForgeIcons.trendingUp,
                  size: 18,
                  color: colors.success,
                ),
                caption: '[CAPTION]',
                text: '[SHORT VALUE]',
              ),
              StageNote(
                caption: '[CAPTION]',
                text: '[SHORT VALUE]',
                trailing: Text(
                  '[CHANGE]',
                  style: TextStyle(
                    color: colors.success,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
