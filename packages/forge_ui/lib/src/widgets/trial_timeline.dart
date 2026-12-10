import 'package:material_ui/material_ui.dart';

import '../icons/forge_icon.dart';
import '../icons/forge_icons.dart';
import '../spacing.dart';
import '../theme/forge_style.dart';

/// One step of a [TrialTimeline]: [marker] in its circle ("5"), or a check
/// when [done]; a bold [title] ("Day 5") and a muted [detail] line.
@immutable
class TrialStep {
  const TrialStep({
    required this.marker,
    required this.title,
    required this.detail,
    this.done = false,
  });

  final String marker;
  final String title;
  final String detail;
  final bool done;
}

/// What happens when during a free trial, top to bottom: each step an
/// accent circle with its marker, joined by a line, its title and detail
/// beside it.
class TrialTimeline extends StatelessWidget {
  const TrialTimeline({super.key, required this.steps});

  final List<TrialStep> steps;

  static const double _circle = 22;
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
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Gap.sm + Gap.xs,
              children: [
                SizedBox(
                  width: _circle,
                  child: Column(
                    children: [
                      Container(
                        width: _circle,
                        height: _circle,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: colors.accent,
                        ),
                        child: step.done
                            ? ForgeIcon(
                                ForgeIcons.check,
                                size: 14,
                                color: colors.onAccent,
                              )
                            // A long marker or large text shrinks to fit.
                            : FittedBox(
                                child: Text(
                                  step.marker,
                                  style: text.labelSmall!.copyWith(
                                    color: colors.onAccent,
                                    fontWeight: FontWeight.w600,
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
                      top: 2,
                      bottom: i < steps.length - 1 ? Gap.md : 0,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Text(
                          step.title,
                          style: text.bodyMedium!.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(step.detail, style: text.bodySmall),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
