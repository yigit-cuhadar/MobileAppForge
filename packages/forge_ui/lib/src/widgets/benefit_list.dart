import 'package:material_ui/material_ui.dart';

import '../icons/forge_icon.dart';
import '../icons/forge_icons.dart';
import '../spacing.dart';
import '../theme/forge_style.dart';

/// One benefit of [BenefitList.pictured]: its [picture] (any widget,
/// decorative), a [title], a [detail] line and an optional [tag] under it
/// ("You said: …").
typedef PicturedBenefit = ({
  Widget picture,
  String title,
  String detail,
  String? tag,
});

/// A short list of benefits, one line each. [BenefitList.numbered] marks
/// each line with its number in an accent-soft circle (a welcome), or a
/// danger-tinted one with [danger] (a list of mistakes), and may end a line
/// with its own [trailing] widget (a button);
/// [BenefitList.checked] with a success check (a card's short list);
/// [BenefitList.pictured] gives each a 64px picture tile, a title, a muted
/// line and an optional success-soft tag (a paywall's benefits).
class BenefitList extends StatelessWidget {
  const BenefitList.numbered(
    this.lines, {
    super.key,
    this.danger = false,
    this.trailing = const {},
  }) : _numbered = true,
       pictured = const [];

  const BenefitList.checked(this.lines, {super.key})
    : _numbered = false,
      danger = false,
      trailing = const {},
      pictured = const [];

  const BenefitList.pictured(this.pictured, {super.key})
    : lines = const [],
      danger = false,
      trailing = const {},
      _numbered = false;

  final List<String> lines;
  final List<PicturedBenefit> pictured;
  final bool danger;

  /// The widget ending a line, by the line's index.
  final Map<int, Widget> trailing;
  final bool _numbered;

  static const double _picture = 64;

  static const double _circle = 28;

  @override
  Widget build(BuildContext context) {
    final style = ForgeStyle.of(context);
    final colors = style.colors;
    final text = Theme.of(context).textTheme;
    if (pictured.isNotEmpty) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Gap.md,
        children: [
          for (final benefit in pictured)
            MergeSemantics(
              child: Row(
                spacing: 12,
                children: [
                  Container(
                    width: _picture,
                    height: _picture,
                    clipBehavior: Clip.antiAlias,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.ground,
                      borderRadius: BorderRadius.circular(style.radii.md),
                    ),
                    child: ExcludeSemantics(child: benefit.picture),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Text(benefit.title, style: text.titleMedium),
                        Text(
                          benefit.detail,
                          style: text.bodyMedium!.copyWith(
                            color: colors.inkMuted,
                          ),
                        ),
                        if (benefit.tag case final tag?) _tag(context, tag),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: _numbered ? Gap.md : Gap.sm,
      children: [
        for (final (i, line) in lines.indexed)
          Row(
            spacing: _numbered ? Gap.md : Gap.sm,
            children: [
              if (_numbered)
                Container(
                  width: _circle,
                  height: _circle,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: danger
                        ? Color.lerp(colors.surface, colors.danger, 0.12)
                        : colors.accentSoft,
                  ),
                  child: Text(
                    '${i + 1}',
                    style: style.data.copyWith(
                      color: danger
                          ? Color.lerp(colors.ink, colors.danger, 0.7)
                          : colors.onAccentSoft,
                    ),
                  ),
                )
              else
                ForgeIcon(ForgeIcons.check, size: 16, color: colors.success),
              Expanded(
                child: Text(
                  line,
                  style: _numbered ? text.bodyLarge : text.bodyMedium,
                ),
              ),
              ?trailing[i],
            ],
          ),
      ],
    );
  }

  /// A success-soft tag that wraps rather than cuts its text.
  static Widget _tag(BuildContext context, String label) {
    final colors = ForgeStyle.of(context).colors;
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Color.lerp(colors.surface, colors.success, 0.16),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall!.copyWith(
              fontWeight: FontWeight.w600,
              color: Color.lerp(colors.ink, colors.success, 0.7),
            ),
          ),
        ),
      ),
    );
  }
}
