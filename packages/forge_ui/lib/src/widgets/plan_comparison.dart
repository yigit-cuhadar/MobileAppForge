import 'package:material_ui/material_ui.dart';

import '../icons/forge_icon.dart';
import '../icons/forge_icons.dart';
import '../spacing.dart';
import '../theme/forge_style.dart';

/// One row of a [PlanComparison]: what it compares and whether each plan
/// has it.
typedef ComparedFeature = ({String label, bool first, bool second});

/// What two plans give, as a compact table for a paywall's first screen:
/// the plans' names ([first], [second]) over two columns, then a row per
/// feature (keep them few and short), a success check where the
/// plan has it and a muted dash where not, rows divided by lines. Screen
/// readers read a row as "[label]: [first] [noLabel], [second]
/// [yesLabel]".
class PlanComparison extends StatelessWidget {
  const PlanComparison({
    super.key,
    required this.first,
    required this.second,
    required this.features,
    required this.yesLabel,
    required this.noLabel,
  });

  /// The plans' names, "Free" and "Premium".
  final String first;
  final String second;
  final List<ComparedFeature> features;
  final String yesLabel;
  final String noLabel;

  static const double _column = 62;
  static const double _check = 20;
  static const double _dash = 10;

  @override
  Widget build(BuildContext context) {
    final colors = ForgeStyle.of(context).colors;
    final text = Theme.of(context).textTheme;
    Widget cell(Widget child) => SizedBox(
      width: _column,
      child: Center(child: child),
    );
    Widget mark(bool has) => cell(
      has
          ? Container(
              width: _check,
              height: _check,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.success,
              ),
              child: ForgeIcon(
                ForgeIcons.check,
                size: 12,
                color: colors.onAccent,
              ),
            )
          : Container(width: _dash, height: 2, color: colors.lineStrong),
    );
    final heading = text.labelSmall!.copyWith(
      fontWeight: FontWeight.w600,
      color: colors.inkMuted,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.only(bottom: Gap.xs + 2),
            child: Row(
              children: [
                const Spacer(),
                cell(Text(first, textAlign: TextAlign.center, style: heading)),
                cell(Text(second, textAlign: TextAlign.center, style: heading)),
              ],
            ),
          ),
        ),
        for (final feature in features)
          Semantics(
            container: true,
            label:
                '${feature.label}: '
                '$first ${feature.first ? yesLabel : noLabel}, '
                '$second ${feature.second ? yesLabel : noLabel}',
            child: ExcludeSemantics(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 2,
                  vertical: Gap.xs + 3,
                ),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: colors.line)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        feature.label,
                        style: text.bodySmall!.copyWith(color: colors.ink),
                      ),
                    ),
                    mark(feature.first),
                    mark(feature.second),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
