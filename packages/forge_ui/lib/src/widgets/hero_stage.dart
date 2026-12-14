import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/forge_style.dart';
import 'page_body.dart';

/// The dark stage at the top of an onboarding or paywall page: a radial
/// gradient of the featured colour, lighter toward the bottom centre and
/// darker at the edges, holding any [child], clipped. Text and icons in it
/// take the on-featured colour, and the status bar is light while the
/// stage is under it.
class HeroStage extends StatelessWidget {
  const HeroStage({super.key, required this.child});

  final Widget child;

  /// Lightness of the stage's centre and edges against the featured
  /// colour's own, which falls at [_middle].
  static const double _centre = 1.65;
  static const double _edge = 0.8;
  static const double _middle = 0.48;

  @override
  Widget build(BuildContext context) {
    final colors = ForgeStyle.of(context).colors;
    final featured = HSLColor.fromColor(colors.featured);
    Color lit(double factor) => featured
        .withLightness((featured.lightness * factor).clamp(0.0, 1.0))
        .toColor();
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ClipRect(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              // The light falls 78% of the way down, as drawn.
              center: const Alignment(0, 0.56),
              radius: 1.2,
              colors: [lit(_centre), colors.featured, lit(_edge)],
              stops: const [0, _middle, 1],
            ),
          ),
          // The ground reaches both edges; what stands on it stays out of
          // the horizontal safe area and centred on a wide screen.
          child: PageBody(
            child: DefaultTextStyle.merge(
              style: TextStyle(color: colors.onFeatured),
              child: IconTheme.merge(
                data: IconThemeData(color: colors.onFeatured),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small card floating on a [HeroStage]: on surface with a soft shadow,
/// an optional [leading] widget (an icon) and an optional muted [caption]
/// over the main [text]. Its text stays in the ink colours on the stage.
class StageNote extends StatelessWidget {
  const StageNote({
    super.key,
    required this.text,
    this.caption,
    this.leading,
    this.trailing,
  });

  final String text;
  final String? caption;
  final Widget? leading;

  /// After [text] on its line: a coloured change ("↑ 2.5").
  final Widget? trailing;

  static const double _radius = 14;

  @override
  Widget build(BuildContext context) {
    final colors = ForgeStyle.of(context).colors;
    final type = Theme.of(context).textTheme;
    final caption = this.caption;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(_radius),
        boxShadow: [
          BoxShadow(
            color: colors.featured.withValues(alpha: 0.35),
            blurRadius: 30,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: IconTheme.merge(
        data: IconThemeData(color: colors.ink),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 9,
          children: [
            ?leading,
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (caption != null)
                    Text(
                      caption,
                      style: type.labelSmall!.copyWith(
                        fontWeight: FontWeight.w400,
                        color: colors.inkMuted,
                      ),
                    ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Flexible(
                        child: Text(
                          text,
                          style: type.labelLarge!.copyWith(
                            fontWeight: FontWeight.w600,
                            color: colors.ink,
                          ),
                        ),
                      ),
                      ?trailing,
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
