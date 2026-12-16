import 'package:material_ui/material_ui.dart';

import '../spacing.dart';
import '../theme/forge_style.dart';

/// The fill colours of a [BandBar] for each place of its value.
class BandBarFills {
  const BandBarFills({
    required this.below,
    required this.within,
    required this.above,
  });

  final Color below;
  final Color within;
  final Color above;
}

/// A labelled progress bar with ticks at a band's [low] and [high] ends.
/// The fill says where [value] is: accent within the band, a soft accent
/// below it, danger above it, or the app's [fills]. [value], [low] and
/// [high] are shares of the track (0–1); [valueLabel] is the figure shown
/// at the end. With [solid], the bar is two-toned: the first [solid] of
/// [value] in the fill, the rest of it in the same fill at
/// [lightOpacity].
class BandBar extends StatelessWidget {
  const BandBar({
    super.key,
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.low,
    required this.high,
    this.fills,
    this.muted = false,
    this.solid,
  }) : assert(0 <= low && low <= high && high <= 1),
       assert(solid == null || (0 <= solid && solid <= value)),
       _compact = false;

  /// The tighter form inside a SectionCard: a 13px label, an 11px figure
  /// and the bar 4px under them.
  const BandBar.compact({
    super.key,
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.low,
    required this.high,
    this.fills,
    this.muted = false,
    this.solid,
  }) : assert(0 <= low && low <= high && high <= 1),
       assert(solid == null || (0 <= solid && solid <= value)),
       _compact = true;

  final String label;
  final String valueLabel;
  final double value;
  final double low;
  final double high;
  final BandBarFills? fills;

  /// The label in ink-muted, for an entry with nothing in it yet (a zero
  /// listed last).
  final bool muted;

  /// The part of [value], as a share of the track, drawn in full colour;
  /// the rest of [value] is the lighter tone. Null draws all of it in full
  /// colour.
  final double? solid;

  /// The opacity of the lighter tone.
  static const lightOpacity = 0.35;
  final bool _compact;

  static const _height = 6.0;
  static const _tickWidth = 1.5;
  static const _tickHeight = 12.0;

  @override
  Widget build(BuildContext context) {
    final style = ForgeStyle.of(context);
    final colors = style.colors;
    final fills =
        this.fills ??
        BandBarFills(
          below: Color.lerp(colors.surface, colors.accent, 0.4)!,
          within: colors.accent,
          above: colors.danger,
        );
    final fill = value > high
        ? fills.above
        : value < low
        ? fills.below
        : fills.within;
    const radius = BorderRadius.all(Radius.circular(_height / 2));
    final text = Theme.of(context).textTheme;
    final labelStyle = (_compact ? text.bodySmall! : text.bodyMedium!).copyWith(
      color: muted ? colors.inkMuted : colors.ink,
    );
    final valueStyle = _compact
        ? style.data.copyWith(fontSize: 11, height: 14 / 11)
        : style.data;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: _compact ? Gap.xs : Gap.sm,
      children: [
        _Heading(
          label: label,
          labelStyle: labelStyle,
          valueLabel: valueLabel,
          valueStyle: valueStyle.copyWith(color: colors.inkMuted),
        ),
        SizedBox(
          height: _height,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              Widget tick(double at) => PositionedDirectional(
                start: at * width,
                top: (_height - _tickHeight) / 2,
                child: Container(
                  width: _tickWidth,
                  height: _tickHeight,
                  color: colors.lineStrong,
                ),
              );
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.surfaceSunken,
                        borderRadius: radius,
                      ),
                    ),
                  ),
                  if (solid != null)
                    PositionedDirectional(
                      start: 0,
                      top: 0,
                      bottom: 0,
                      width: value.clamp(0.0, 1.0) * width,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: fill.withValues(alpha: lightOpacity),
                          borderRadius: radius,
                        ),
                      ),
                    ),
                  PositionedDirectional(
                    start: 0,
                    top: 0,
                    bottom: 0,
                    width: (solid ?? value).clamp(0.0, 1.0) * width,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: fill,
                        borderRadius: radius,
                      ),
                    ),
                  ),
                  tick(low),
                  tick(high),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// A bar's label with its figure at the end, and under it when the two
/// no longer fit one line: at a large text size the label would otherwise
/// wrap under the figure and run into it.
class _Heading extends StatelessWidget {
  const _Heading({
    required this.label,
    required this.labelStyle,
    required this.valueLabel,
    required this.valueStyle,
  });

  final String label;
  final TextStyle labelStyle;
  final String valueLabel;
  final TextStyle valueStyle;

  double _width(BuildContext context, String text, TextStyle style) =>
      (TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout()).width;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final fits =
          _width(context, label, labelStyle) +
              Gap.sm +
              _width(context, valueLabel, valueStyle) <=
          constraints.maxWidth;
      final value = Text(valueLabel, style: valueStyle);
      return fits
          ? Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(child: Text(label, style: labelStyle)),
                value,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: labelStyle),
                value,
              ],
            );
    },
  );
}
