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

/// What happens when during a free trial, as one strip in a surface card:
/// the first step's circle (filled) and its title over its detail at the
/// start, the last step's (outlined) at the end, its lines end-aligned, and
/// between them a track with its first part filled in accent. A step
/// between the two is a small dot on the track holding its icon; two steps
/// or more. Screen readers read each step's title and detail in order.
class TrialTimeline extends StatelessWidget {
  const TrialTimeline({super.key, required this.steps});

  final List<TrialStep> steps;

  static const double _circle = 26;
  static const double _dot = 16;
  static const double _track = 2;
  static const double _border = 1.5;

  /// The track's filled share: today, a little way in.
  static const double _filled = 0.3;

  /// The track's least width; each end's text takes at most half the rest.
  static const double _minTrack = 48;

  @override
  Widget build(BuildContext context) {
    final style = ForgeStyle.of(context);
    final colors = style.colors;
    final text = Theme.of(context).textTheme;
    final first = steps.first;
    final last = steps.last;
    final middle = steps.sublist(1, steps.length - 1);

    Widget circle(ForgeIconData icon, {required bool filled}) => Container(
      width: _circle,
      height: _circle,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: filled ? colors.accent : colors.surface,
        border: filled
            ? null
            : Border.all(color: colors.lineStrong, width: _border),
      ),
      child: ForgeIcon(
        icon,
        size: 14,
        color: filled ? colors.onAccent : colors.accent,
      ),
    );

    Widget lines(TrialStep step, {required bool end}) => Column(
      crossAxisAlignment: end
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        for (final (line, muted) in [(step.title, false), (step.detail, true)])
          Text(
            line,
            textAlign: end ? TextAlign.end : TextAlign.start,
            style: text.bodySmall!.copyWith(
              fontWeight: muted ? null : FontWeight.w600,
              color: muted ? colors.inkMuted : colors.ink,
            ),
          ),
      ],
    );

    final track = SizedBox(
      height: _dot,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            height: _track,
            alignment: AlignmentDirectional.centerStart,
            decoration: BoxDecoration(
              color: colors.line,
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final step in middle)
                Semantics(
                  label: '${step.title}\n${step.detail}',
                  child: Container(
                    width: _dot,
                    height: _dot,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.surface,
                      border: Border.all(
                        color: colors.lineStrong,
                        width: _border,
                      ),
                    ),
                    child: ForgeIcon(step.icon, size: 9, color: colors.accent),
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Gap.sm + Gap.xs,
        vertical: Gap.sm,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(style.radii.md),
        border: Border.all(color: colors.line),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final room =
              (constraints.maxWidth - 2 * _circle - 4 * Gap.sm - _minTrack) / 2;
          Widget side(Widget child) => ConstrainedBox(
            constraints: BoxConstraints(maxWidth: room < 0 ? 0 : room),
            child: child,
          );
          return Row(
            spacing: Gap.sm,
            children: [
              MergeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: Gap.sm,
                  children: [
                    ExcludeSemantics(child: circle(first.icon, filled: true)),
                    side(lines(first, end: false)),
                  ],
                ),
              ),
              Expanded(child: track),
              MergeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: Gap.sm,
                  children: [
                    ExcludeSemantics(child: circle(last.icon, filled: false)),
                    side(lines(last, end: true)),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
