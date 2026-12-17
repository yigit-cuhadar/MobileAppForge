import 'package:material_ui/material_ui.dart';

import '../theme/forge_style.dart';
import 'unit_direction.dart';

/// A card's big figure: [value] at 34/38 semibold with tabular figures,
/// its [unit] after it at 15 medium in ink-muted, on one baseline. The
/// pair keeps its order in a right-to-left page ([unitDirection]) and the
/// figure still sits at the page's start.
class UnitFigure extends StatelessWidget {
  const UnitFigure(this.value, {super.key, required this.unit});

  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final style = ForgeStyle.of(context);
    return Text.rich(
      TextSpan(
        text: value,
        children: [
          TextSpan(
            text: ' $unit',
            style: Theme.of(context).textTheme.bodyLarge!.copyWith(
              fontWeight: FontWeight.w500,
              letterSpacing: 0,
              color: style.colors.inkMuted,
            ),
          ),
        ],
      ),
      style: style.dataLg.copyWith(
        fontSize: 34,
        height: 38 / 34,
        letterSpacing: -0.68,
        color: style.colors.ink,
      ),
      textDirection: unitDirection(unit),
      textAlign: Directionality.of(context) == TextDirection.rtl
          ? TextAlign.right
          : TextAlign.left,
    );
  }
}
