import 'package:material_ui/material_ui.dart';

import '../icons/forge_icon.dart';
import '../icons/forge_icons.dart';
import '../spacing.dart';
import '../theme/forge_style.dart';

enum ForgeTagKind {
  /// A plain mark on surface-sunken.
  neutral,

  /// A category on accent-soft.
  category,

  /// A record, on a soft success tint.
  record,

  /// Where a record came from, on a soft info tint.
  source,

  /// Filled accent with a lock, the same everywhere.
  premium,

  /// Filled accent with no icon: a state that stands out, such as the
  /// one in use.
  strong,

  /// No fill, the label in ink-muted.
  plain,
}

/// A small soft-filled label: 22px tall, 11px semibold, with an optional
/// [icon] before the label in the label's colour.
class ForgeTag extends StatelessWidget {
  const ForgeTag(
    this.label, {
    super.key,
    this.kind = ForgeTagKind.neutral,
    this.icon,
  });

  final String label;
  final ForgeTagKind kind;
  final ForgeIconData? icon;

  static const double height = 22;

  @override
  Widget build(BuildContext context) {
    final p = ForgeStyle.of(context).colors;
    // A tinted fill takes the role mixed toward ink as its text, for 4.5:1.
    (Color, Color) tint(Color role, double amount) =>
        (Color.lerp(p.surface, role, amount)!, Color.lerp(p.ink, role, 0.7)!);
    final (fill, ink) = switch (kind) {
      ForgeTagKind.neutral => (p.surfaceSunken, p.inkMuted),
      ForgeTagKind.category => (p.accentSoft, p.onAccentSoft),
      ForgeTagKind.record => tint(p.success, 0.16),
      ForgeTagKind.source => tint(p.info, 0.14),
      ForgeTagKind.premium || ForgeTagKind.strong => (p.accent, p.onAccent),
      ForgeTagKind.plain => (null, p.inkMuted),
    };
    final premium = kind == ForgeTagKind.premium;
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: const BorderRadius.all(Radius.circular(6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (premium) ...[
            ForgeIcon(ForgeIcons.lock, size: 11, weight: 2.6, color: ink),
            const SizedBox(width: Gap.xs),
          ] else if (icon case final icon?) ...[
            ForgeIcon(icon, size: 12, color: ink),
            const SizedBox(width: Gap.xs),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall!.copyWith(
                color: ink,
                fontWeight: premium ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A change figure ("−0.6 kg in 2 weeks") in a soft tag beside a big
/// figure: success when it goes the way the app calls good ([isGood]),
/// danger when not, neutral on surface-sunken when neither (null). The
/// label is `data` at 500, on a 14% tint whose role, mixed toward ink,
/// colours the text, as on [ForgeTag].
class ChangeTag extends StatelessWidget {
  const ChangeTag(this.label, {super.key, this.isGood});

  final String label;
  final bool? isGood;

  @override
  Widget build(BuildContext context) {
    final style = ForgeStyle.of(context);
    final p = style.colors;
    (Color, Color) tint(Color role) =>
        (Color.lerp(p.surface, role, 0.14)!, Color.lerp(p.ink, role, 0.7)!);
    final (fill, ink) = switch (isGood) {
      true => tint(p.success),
      false => tint(p.danger),
      null => (p.surfaceSunken, p.inkMuted),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: const BorderRadius.all(Radius.circular(6)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: 2),
        child: Text(
          label,
          style: style.data.copyWith(fontWeight: FontWeight.w500, color: ink),
        ),
      ),
    );
  }
}
