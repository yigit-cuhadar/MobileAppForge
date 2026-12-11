import 'package:material_ui/material_ui.dart';

import '../spacing.dart';
import '../theme/forge_style.dart';

/// One step of [NumberedSteps]: a bold [title] and a muted [detail].
typedef NumberedStep = ({String title, String detail});

/// How something works, top to bottom: each step a numbered circle, the
/// first filled with the accent and the rest accent-soft, joined by a line,
/// with its title and detail beside it. Screen readers read the steps in
/// order, each as one item.
class NumberedSteps extends StatelessWidget {
  const NumberedSteps(this.steps, {super.key});

  final List<NumberedStep> steps;

  static const double _circle = 32;
  static const double _line = 2;

  @override
  Widget build(BuildContext context) {
    final colors = ForgeStyle.of(context).colors;
    final text = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, step) in steps.indexed)
          MergeSemantics(
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  SizedBox(
                    width: _circle,
                    child: Column(
                      children: [
                        Container(
                          width: _circle,
                          height: _circle,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.all(Gap.xs),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: i == 0 ? colors.accent : colors.accentSoft,
                          ),
                          // Large text shrinks inside the circle.
                          child: FittedBox(
                            child: Text(
                              '${i + 1}',
                              style: text.labelLarge!.copyWith(
                                fontWeight: FontWeight.w600,
                                color: i == 0
                                    ? colors.onAccent
                                    : colors.onAccentSoft,
                              ),
                            ),
                          ),
                        ),
                        if (i < steps.length - 1)
                          Expanded(
                            child: Container(width: _line, color: colors.line),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: Gap.xs,
                        bottom: i < steps.length - 1 ? Gap.md : 0,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text(step.title, style: text.titleMedium),
                          Text(
                            step.detail,
                            style: text.bodyMedium!.copyWith(
                              color: colors.inkMuted,
                            ),
                          ),
                        ],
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
}
