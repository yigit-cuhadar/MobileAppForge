import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';

import '../icons/forge_icon.dart';
import '../icons/forge_icons.dart';
import '../spacing.dart';
import '../theme/forge_palette.dart';
import '../theme/forge_preset.dart';
import '../theme/forge_style.dart';
import 'pressable.dart';

/// The status a [ForgeChip] stands for.
enum ForgeChipTone {
  /// Surface with a line-strong border; accent-soft while selected.
  neutral,

  /// A soft success tint; filled success while selected.
  success,

  /// A soft danger tint; filled danger while selected.
  danger,
}

/// An outlined 36px chip: an action, or a filter that is [selected] (with a
/// check unless [showCheck] is false, or a [count] badge in its place). A
/// [locked] chip shows a lock before the label and stays tappable:
/// [onPressed] then opens the paywall. The chip takes taps across a 44px
/// band; [ForgeChip.series] is the small form for a chart's series. A
/// chip with [onOptions] opens its item's options. A [tone] other than
/// neutral marks a status, such as right and wrong answers.
class ForgeChip extends StatelessWidget {
  const ForgeChip({
    super.key,
    required this.label,
    required this.onPressed,
    this.selected = false,
    this.showCheck = true,
    this.count,
    this.locked = false,
    this.leading,
    this.onOptions,
    this.optionsLabel,
    this.tone = ForgeChipTone.neutral,
  }) : assert(
         (onOptions == null) == (optionsLabel == null),
         'Name the options for screen readers.',
       ),
       sample = null,
       removeHint = null,
       _menu = false,
       _add = false,
       _day = false;

  /// An unset filter that opens a menu or sheet of its values: the filter's
  /// name with a ▾ after it.
  const ForgeChip.menu({
    super.key,
    required this.label,
    required this.onPressed,
  }) : selected = false,
       showCheck = false,
       count = null,
       locked = false,
       leading = null,
       onOptions = null,
       optionsLabel = null,
       sample = null,
       removeHint = null,
       tone = ForgeChipTone.neutral,
       _menu = true,
       _add = false,
       _day = false;

  /// Adds an item to a row of chips: a + before the [label], both in
  /// ink-muted.
  const ForgeChip.add({super.key, required this.label, required this.onPressed})
    : selected = false,
      showCheck = false,
      count = null,
      locked = false,
      leading = const ForgeIcon(ForgeIcons.add, size: 16),
      onOptions = null,
      optionsLabel = null,
      sample = null,
      removeHint = null,
      tone = ForgeChipTone.neutral,
      _menu = false,
      _add = true,
      _day = false;

  /// A small 28px chip for a chart series: the series' [sample] (a short
  /// line in its colour, or an icon) before the label, no check.
  const ForgeChip.series({
    super.key,
    required this.label,
    required Widget this.sample,
    required this.onPressed,
    this.selected = false,
  }) : count = null,
       locked = false,
       showCheck = false,
       leading = null,
       onOptions = null,
       optionsLabel = null,
       removeHint = null,
       tone = ForgeChipTone.neutral,
       _menu = false,
       _add = false,
       _day = false;

  /// One toggle of a row of equal chips, such as the weekdays of a week:
  /// the [label] centred and, while [selected], an accent fill with its
  /// label on it, so the row reads at a glance. The app gives each chip the
  /// same width (an [Expanded] per chip); the label never wraps.
  const ForgeChip.day({
    super.key,
    required this.label,
    required this.onPressed,
    required this.selected,
  }) : showCheck = false,
       count = null,
       locked = false,
       leading = null,
       onOptions = null,
       optionsLabel = null,
       sample = null,
       removeHint = null,
       tone = ForgeChipTone.neutral,
       _menu = false,
       _add = false,
       _day = true;

  /// An active filter above a list: the chosen look with a close icon on
  /// the right; tapping it calls [onRemoved]. Screen readers announce
  /// [removeHint] ("Removes the filter").
  const ForgeChip.removable({
    super.key,
    required this.label,
    required VoidCallback onRemoved,
    required String this.removeHint,
  }) : onPressed = onRemoved,
       selected = true,
       showCheck = false,
       count = null,
       locked = false,
       leading = null,
       onOptions = null,
       optionsLabel = null,
       sample = null,
       tone = ForgeChipTone.neutral,
       _menu = false,
       _add = false,
       _day = false;

  final String label;
  final VoidCallback onPressed;
  final bool selected;

  /// False for a selected chip marked by its fill and border alone.
  final bool showCheck;
  final int? count;
  final bool locked;

  /// An icon before the label, 14px in the label's ink unless it sets its
  /// own (an add icon, a danger alert).
  final Widget? leading;

  /// Opens the item's options (a menu): a long press, and while [selected]
  /// a tap on the chip or on the ⋯ it then shows at its end.
  final VoidCallback? onOptions;

  /// What screen readers call the options ("Item options").
  final String? optionsLabel;
  final ForgeChipTone tone;

  bool get _options => selected && onOptions != null;
  final Widget? sample;
  final String? removeHint;
  final bool _menu;
  final bool _add;
  final bool _day;

  bool get _removable => removeHint != null;

  static const double height = 36;
  static const double seriesHeight = 28;

  @override
  Widget build(BuildContext context) {
    final style = ForgeStyle.of(context);
    final p = style.colors;
    final text = Theme.of(context).textTheme;
    final sample = this.sample;
    if (sample != null) {
      final ink = selected ? p.onAccentSoft : p.inkMuted;
      return _frame(
        _neutralLook(p, ink),
        height: seriesHeight,
        padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
        child: IconTheme.merge(
          data: IconThemeData(color: ink),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: Gap.sm,
            children: [
              sample,
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.labelMedium!.copyWith(
                    color: ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final look = _day
        ? _dayLook(p)
        : switch (tone) {
            ForgeChipTone.neutral => _neutralLook(
              p,
              selected
                  ? p.onAccentSoft
                  : _add
                  ? p.inkMuted
                  : p.ink,
            ),
            ForgeChipTone.success => _tonedLook(p, p.success),
            ForgeChipTone.danger => _tonedLook(p, p.danger),
          };
    final ink = look.ink;
    return _frame(
      look,
      height: height,
      padding: _day
          ? const EdgeInsets.symmetric(horizontal: Gap.xs)
          : EdgeInsetsDirectional.only(
              start: Gap.md,
              end: _removable || _menu || _options ? Gap.sm : Gap.md,
            ),
      child: Row(
        mainAxisSize: _day ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: _menu ? Gap.xs : Gap.sm,
        children: [
          if (locked) ForgeIcon(ForgeIcons.lock, size: 14, color: ink),
          if (leading case final leading?)
            IconTheme.merge(
              data: IconThemeData(size: 14, color: ink),
              child: leading,
            ),
          if (selected && showCheck && count == null)
            ForgeIcon(ForgeIcons.check, size: 14, weight: 3, color: ink),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: _day ? TextAlign.center : null,
              style: text.bodySmall!.copyWith(
                color: ink,
                fontWeight: _day && selected
                    ? FontWeight.w600
                    : FontWeight.w500,
              ),
            ),
          ),
          if (count != null)
            Container(
              constraints: const BoxConstraints(minWidth: 18),
              height: 18,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: p.accent,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                '$count',
                style: style.data.copyWith(
                  fontSize: 11,
                  height: 1,
                  color: p.onAccent,
                ),
              ),
            ),
          if (_removable) ForgeIcon(ForgeIcons.close, size: 14, color: ink),
          if (_menu) ForgeIcon(ForgeIcons.expandMore, size: 16, color: ink),
          if (_options)
            Semantics(
              container: true,
              button: true,
              label: optionsLabel,
              onTap: onOptions,
              child: ForgeIcon(ForgeIcons.moreHoriz, size: 16, color: ink),
            ),
        ],
      ),
    );
  }

  // A day toggle is read in a row of seven, so its selected state is the
  // accent fill itself, not a tint with a check.
  _Look _dayLook(ForgePalette p) => selected
      ? _Look(p.accent, Border.all(color: p.accent, width: 1.5), p.onAccent)
      : _Look(p.surface, Border.all(color: p.lineStrong), p.ink);

  _Look _neutralLook(ForgePalette p, Color ink) => selected
      ? _Look(p.accentSoft, Border.all(color: p.accent, width: 1.5), ink)
      : _Look(p.surface, Border.all(color: p.lineStrong), ink);

  // A tint takes the status mixed toward ink as its text, for 4.5:1; the
  // filled status takes surface (white in light).
  _Look _tonedLook(ForgePalette p, Color status) => selected
      ? _Look(status, Border.all(color: status, width: 1.5), p.surface)
      : _Look(
          Color.lerp(p.surface, status, 0.12)!,
          Border.all(color: Color.lerp(p.surface, status, 0.3)!),
          Color.lerp(p.ink, status, 0.7)!,
        );

  Widget _frame(
    _Look look, {
    required double height,
    required EdgeInsetsGeometry padding,
    required Widget child,
  }) {
    return Semantics(
      button: true,
      selected: selected,
      hint: removeHint,
      customSemanticsActions: onOptions == null
          ? null
          : {CustomSemanticsAction(label: optionsLabel!): onOptions!},
      child: Pressable(
        onTap: _options ? onOptions : onPressed,
        onLongPress: onOptions,
        height: height,
        builder: (context, _) => Container(
          height: height,
          padding: padding,
          decoration: BoxDecoration(
            color: look.fill,
            borderRadius: const BorderRadius.all(
              Radius.circular(ForgeRadii.button),
            ),
            border: look.border,
          ),
          child: child,
        ),
      ),
    );
  }
}

class _Look {
  const _Look(this.fill, this.border, this.ink);

  final Color fill;
  final Border border;
  final Color ink;
}
