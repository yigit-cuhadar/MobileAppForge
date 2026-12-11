import 'package:material_ui/material_ui.dart';

import '../icons/forge_icon.dart';
import '../spacing.dart';
import '../theme/forge_style.dart';

/// One step of a [TrialTimeline]: the [icon] in its circle, a bold
/// [title] (a date, "Dec 16") and a muted [detail] ("We remind you").
@immutable
class TrialStep {
  const TrialStep({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final ForgeIconData icon;
  final String title;
  final String detail;
}

/// What happens when during a free trial, in one row: a track with the
/// first step's part filled in accent, a small circle per step holding its
/// icon (the first filled), and under each its title and detail, the
/// first at the leading edge, the last at the trailing edge, the others
/// centred; two steps or more. Screen readers read each step's title and detail in order.
class TrialTimeline extends StatelessWidget {
  const TrialTimeline({super.key, required this.steps});

  final List<TrialStep> steps;

  static const double _circle = 22;
  static const double _track = 3;
  static const double _border = 2;

  /// The track's filled share: today, just past the first step.
  static const double _filled = 0.08;

  @override
  Widget build(BuildContext context) {
    final colors = ForgeStyle.of(context).colors;
    final text = Theme.of(context).textTheme;
    final last = steps.length - 1;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Gap.sm,
      children: [
        ExcludeSemantics(
          child: SizedBox(
            height: _circle,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: _circle / 2),
                  child: Container(
                    height: _track,
                    alignment: AlignmentDirectional.centerStart,
                    decoration: BoxDecoration(
                      color: colors.surfaceSunken,
                      borderRadius: BorderRadius.circular(_track / 2),
                    ),
                    child: FractionallySizedBox(
                      widthFactor: _filled,
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.accent,
                          borderRadius: BorderRadius.circular(_track / 2),
                        ),
                      ),
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final (i, step) in steps.indexed)
                      Container(
                        width: _circle,
                        height: _circle,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i == 0 ? colors.accent : colors.surface,
                          border: i == 0
                              ? null
                              : Border.all(
                                  color: colors.lineStrong,
                                  width: _border,
                                ),
                        ),
                        child: ForgeIcon(
                          step.icon,
                          size: 12,
                          color: i == 0 ? colors.onAccent : colors.accent,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Gap.sm,
          children: [
            for (final (i, step) in steps.indexed)
              Expanded(
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: switch (i) {
                      0 => CrossAxisAlignment.start,
                      _ when i == last => CrossAxisAlignment.end,
                      _ => CrossAxisAlignment.center,
                    },
                    children: [
                      for (final (line, muted) in [
                        (step.title, false),
                        (step.detail, true),
                      ])
                        Text(
                          line,
                          textAlign: switch (i) {
                            0 => TextAlign.start,
                            _ when i == last => TextAlign.end,
                            _ => TextAlign.center,
                          },
                          style: text.bodySmall!.copyWith(
                            fontWeight: muted ? null : FontWeight.w600,
                            color: muted ? colors.inkMuted : colors.ink,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
