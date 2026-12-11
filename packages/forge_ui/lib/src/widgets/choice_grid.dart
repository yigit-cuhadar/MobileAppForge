import 'dart:ui' show SemanticsRole;

import 'package:material_ui/material_ui.dart';

import '../icons/forge_icon.dart';
import '../icons/forge_icons.dart';
import '../spacing.dart';
import '../theme/forge_style.dart';
import 'card_frame.dart';
import 'forge_button.dart';
import 'forge_icon_button.dart';
import 'forge_tag.dart';
import 'radio_mark.dart';

/// One answer of a [ChoiceGrid].
class ChoiceOption {
  const ChoiceOption({
    required this.label,
    this.hint,
    this.tag,
    this.trailing,
    this.enabled = true,
    this.onInfo,
    this.infoLabel,
    this.picture,
    this.icon,
  }) : assert(
         (onInfo == null) == (infoLabel == null),
         'Give the info button a label and an action together.',
       );

  final String label;

  /// Without a hint the row shows its label alone, vertically centred.
  final String? hint;

  /// A tag right after the label, such as the option the app recommends.
  final ForgeTag? tag;

  /// A widget at the row's end, vertically centred, before the info button
  /// (a lock tag, a count). A tap on it still picks the row. List rows only;
  /// picture tiles show none.
  final Widget? trailing;

  /// A disabled row fades to 40%, takes no taps and reads as disabled.
  final bool enabled;

  /// Shows a muted info button at the row's end; the app opens what the
  /// option holds. A tap elsewhere on the row still picks it.
  final VoidCallback? onInfo;

  /// What screen readers call the info button ("Details of [OPTION]").
  final String? infoLabel;

  /// What the option looks like, on top of its [ChoiceGrid.pictures] tile:
  /// an image, a live view, any widget. The tile sets its size; screen
  /// readers hear the label instead.
  final Widget? picture;

  /// A 44px tile at the start of an [ChoiceListForm.outlined] row: the icon
  /// in accent on the ground colour, on-accent on the accent once chosen.
  final ForgeIconData? icon;
}

/// How the rows of a [ChoiceGrid.list] are drawn.
enum ChoiceListForm {
  /// 44px rows, the hint beside the label as a one-line meaning.
  inline,

  /// Rows at least 60px tall, the hint on a second line.
  stacked,

  /// Rows at least 68px tall on surface in a line border, 8px apart: an
  /// optional icon tile, the label with the hint on a second line, and a
  /// round mark at the end. The chosen row has a 2px accent border and
  /// its mark filled in accent with a check.
  outlined,
}

/// A question on a card: the [title], its [detail], and a single column of
/// [options], each a 56px row with a radio, the label and its hint. The
/// [selected] row sits on accent-soft; keyboard focus is a 2px accent ring.
/// With [onSkip] the header carries a [skipLabel] text button. The options
/// read as a radio group.
class ChoiceGrid extends StatelessWidget {
  const ChoiceGrid({
    super.key,
    required this.title,
    required this.detail,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.onSkip,
    this.skipLabel,
  }) : assert(
         (onSkip == null) == (skipLabel == null),
         'Give Skip a label and an action together.',
       ),
       form = null,
       _pictures = false;

  /// The options alone, with no card or header, for a panel or page that
  /// asks the question itself.
  const ChoiceGrid.list({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    required ChoiceListForm this.form,
  }) : title = null,
       detail = null,
       onSkip = null,
       skipLabel = null,
       _pictures = false;

  /// The options alone as tiles, two to a row: each option's
  /// [ChoiceOption.picture] at 9:16 on top, the radio, label and hint under
  /// it. A tap anywhere on a tile picks it; the chosen tile sits on
  /// accent-soft. Every option needs a picture; tiles show no tag or info
  /// button.
  const ChoiceGrid.pictures({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
  }) : title = null,
       detail = null,
       onSkip = null,
       skipLabel = null,
       form = null,
       _pictures = true;

  final String? title;
  final String? detail;
  final List<ChoiceOption> options;

  /// The chosen option's index, or null.
  final int? selected;
  final ValueChanged<int> onSelected;
  final VoidCallback? onSkip;
  final String? skipLabel;

  /// The list form's rows; null on the card and the tiles.
  final ChoiceListForm? form;

  final bool _pictures;

  Widget _tiles() {
    assert(
      options.every(
        (o) =>
            o.picture != null &&
            o.tag == null &&
            o.trailing == null &&
            o.onInfo == null &&
            o.icon == null,
      ),
      'Picture tiles need a picture and show no tag, trailing widget or info button.',
    );
    Widget tile(int i) => _ChoiceTile(
      option: options[i],
      selected: i == selected,
      onTap: options[i].enabled ? () => onSelected(i) : null,
    );
    return Semantics(
      container: true,
      role: SemanticsRole.radioGroup,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Gap.sm,
        children: [
          for (var i = 0; i < options.length; i += 2)
            // Tiles of a row share the taller one's height.
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Gap.sm,
                children: [
                  Expanded(child: tile(i)),
                  Expanded(
                    child: i + 1 < options.length
                        ? tile(i + 1)
                        : const SizedBox(),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_pictures) return _tiles();
    assert(
      form == ChoiceListForm.outlined || options.every((o) => o.icon == null),
      'Only outlined rows show an icon.',
    );
    final rows = Semantics(
      container: true,
      role: SemanticsRole.radioGroup,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: switch (form) {
          null => Gap.xs,
          ChoiceListForm.inline => 2,
          ChoiceListForm.stacked => 6,
          ChoiceListForm.outlined => Gap.sm,
        },
        children: [
          for (var i = 0; i < options.length; i++)
            if (form == ChoiceListForm.outlined)
              _OutlinedRow(
                option: options[i],
                selected: i == selected,
                onTap: options[i].enabled ? () => onSelected(i) : null,
              )
            else
              _ChoiceRow(
                option: options[i],
                form: form,
                selected: i == selected,
                onTap: options[i].enabled ? () => onSelected(i) : null,
              ),
        ],
      ),
    );
    final title = this.title;
    if (title == null) return rows;
    final style = ForgeStyle.of(context);
    final text = Theme.of(context).textTheme;
    return CardFrame(
      child: Padding(
        padding: const EdgeInsets.all(Gap.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Gap.md,
          children: [
            Row(
              spacing: Gap.sm,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(title, style: text.titleMedium),
                      Text(
                        detail!,
                        style: text.labelMedium!.copyWith(
                          fontWeight: FontWeight.w400,
                          color: style.colors.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (skipLabel case final skipLabel?)
                  ForgeButton(
                    label: skipLabel,
                    onPressed: onSkip,
                    variant: ForgeButtonVariant.text,
                  ),
              ],
            ),
            rows,
          ],
        ),
      ),
    );
  }
}

/// One radio of the group: its semantics, focus, Enter and tap, faded when
/// disabled ([onTap] null). [builder] draws it, ringed while [focused].
class _Choice extends StatefulWidget {
  const _Choice({
    required this.selected,
    required this.onTap,
    required this.builder,
  });

  final bool selected;
  final VoidCallback? onTap;
  final Widget Function(bool focused) builder;

  @override
  State<_Choice> createState() => _ChoiceState();
}

class _ChoiceState extends State<_Choice> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final onTap = widget.onTap;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: widget.selected,
      enabled: onTap != null,
      child: FocusableActionDetector(
        enabled: onTap != null,
        onShowFocusHighlight: (focused) => setState(() => _focused = focused),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => onTap?.call(),
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Opacity(
            opacity: onTap == null ? 0.4 : 1,
            child: widget.builder(_focused),
          ),
        ),
      ),
    );
  }
}

/// The 2px accent ring of a focused choice, drawn outside its edge.
Border _focusRing(ForgeStyle style) =>
    Border.all(color: style.colors.accent, width: 2, strokeAlign: 3);

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    required this.option,
    required this.form,
    required this.selected,
    required this.onTap,
  });

  final ChoiceOption option;
  final ChoiceListForm? form;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final style = ForgeStyle.of(context);
    final colors = style.colors;
    final text = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(style.radii.md);
    final labelText = Text(
      option.label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: text.titleMedium!.copyWith(
        color: selected ? colors.onAccentSoft : colors.ink,
      ),
    );
    final tag = option.tag;
    final label = tag == null
        ? labelText
        // The tag moves under the label when they do not fit side by side.
        : Wrap(
            spacing: Gap.sm,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [labelText, tag],
          );
    final hintText = option.hint;
    Widget hint(String hint, TextStyle role) => Text(
      hint,
      maxLines: form == ChoiceListForm.stacked ? null : 1,
      overflow: form == ChoiceListForm.stacked ? null : TextOverflow.ellipsis,
      style: role.copyWith(fontWeight: FontWeight.w400, color: colors.inkMuted),
    );
    final info = option.onInfo;
    final start = switch (form) {
      null => Gap.md,
      ChoiceListForm.inline => 10.0,
      ChoiceListForm.stacked || ChoiceListForm.outlined => 14.0,
    };
    return _Choice(
      selected: selected,
      onTap: onTap,
      builder: (focused) => Container(
        height: switch (form) {
          null => 56,
          ChoiceListForm.inline => 44,
          ChoiceListForm.stacked || ChoiceListForm.outlined => null,
        },
        constraints: form == ChoiceListForm.stacked
            ? const BoxConstraints(minHeight: 60)
            : null,
        padding: EdgeInsetsDirectional.only(
          start: start,
          end: info == null ? start : Gap.xs,
        ),
        decoration: BoxDecoration(
          color: selected ? colors.accentSoft : colors.surface,
          borderRadius: radius,
          border: focused ? _focusRing(style) : null,
        ),
        child: Row(
          spacing: form == null ? Gap.md : 12,
          children: [
            RadioMark(selected: selected),
            Expanded(
              child: switch ((hintText, form)) {
                (null, _) => label,
                (final hintText?, ChoiceListForm.stacked) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  spacing: 2,
                  children: [label, hint(hintText, text.labelMedium!)],
                ),
                (final hintText?, _) => Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  spacing: form == null ? Gap.sm : 12,
                  children: [
                    Flexible(child: label),
                    Flexible(child: hint(hintText, text.bodySmall!)),
                  ],
                ),
              },
            ),
            ?option.trailing,
            if (info != null)
              ForgeIconButton(
                icon: ForgeIcons.info,
                label: option.infoLabel!,
                onPressed: info,
              ),
          ],
        ),
      ),
    );
  }
}

/// A row of [ChoiceListForm.outlined].
class _OutlinedRow extends StatelessWidget {
  const _OutlinedRow({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final ChoiceOption option;
  final bool selected;
  final VoidCallback? onTap;

  static const double _tile = 44;
  static const double _mark = 22;

  @override
  Widget build(BuildContext context) {
    final style = ForgeStyle.of(context);
    final colors = style.colors;
    final text = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(style.radii.lg);
    final icon = option.icon;
    final hint = option.hint;
    final tag = option.tag;
    final info = option.onInfo;
    final label = Text(option.label, style: text.titleMedium);
    return _Choice(
      selected: selected,
      onTap: onTap,
      builder: (focused) => Container(
        constraints: const BoxConstraints(minHeight: 68),
        padding: EdgeInsetsDirectional.only(
          start: 14,
          end: info == null ? 14 : Gap.xs,
          top: 12,
          bottom: 12,
        ),
        decoration: BoxDecoration(color: colors.surface, borderRadius: radius),
        // Over the row, so the chosen row's wider border moves nothing.
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: focused
              ? _focusRing(style)
              : selected
              ? Border.all(color: colors.accent, width: 2)
              : Border.all(color: colors.line),
        ),
        child: Row(
          spacing: 14,
          children: [
            if (icon != null)
              Container(
                width: _tile,
                height: _tile,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? colors.accent : colors.ground,
                  borderRadius: BorderRadius.circular(style.radii.md),
                ),
                child: ForgeIcon(
                  icon,
                  size: 22,
                  color: selected ? colors.onAccent : colors.accent,
                ),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                spacing: 2,
                children: [
                  if (tag == null)
                    label
                  else
                    Wrap(
                      spacing: Gap.sm,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [label, tag],
                    ),
                  if (hint != null)
                    Text(
                      hint,
                      style: text.labelMedium!.copyWith(
                        fontWeight: FontWeight.w400,
                        color: colors.inkMuted,
                      ),
                    ),
                ],
              ),
            ),
            ?option.trailing,
            Container(
              width: _mark,
              height: _mark,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? colors.accent : null,
                border: selected
                    ? null
                    : Border.all(color: colors.lineStrong, width: 1.6),
              ),
              child: selected
                  ? ForgeIcon(
                      ForgeIcons.check,
                      size: 14,
                      color: colors.onAccent,
                    )
                  : null,
            ),
            if (info != null)
              ForgeIconButton(
                icon: ForgeIcons.info,
                label: option.infoLabel!,
                onPressed: info,
              ),
          ],
        ),
      ),
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final ChoiceOption option;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final style = ForgeStyle.of(context);
    final colors = style.colors;
    final text = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(style.radii.lg);
    final hint = option.hint;
    return _Choice(
      selected: selected,
      onTap: onTap,
      builder: (focused) => Container(
        decoration: BoxDecoration(
          color: selected ? colors.accentSoft : colors.surface,
          borderRadius: radius,
        ),
        // Over the picture, so it cannot cover the edge.
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: focused
              ? _focusRing(style)
              : style.cardBorder == 0
              ? null
              : Border.all(color: colors.line, width: style.cardBorder),
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 9 / 16,
                child: Padding(
                  padding: const EdgeInsets.only(top: Gap.md),
                  child: ExcludeSemantics(child: option.picture),
                ),
              ),
              Expanded(
                child: Container(
                  constraints: const BoxConstraints(minHeight: 52),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: Gap.sm,
                  ),
                  child: Row(
                    spacing: 12,
                    children: [
                      RadioMark(selected: selected),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          spacing: 2,
                          children: [
                            Text(
                              option.label,
                              style: text.titleMedium!.copyWith(
                                color: selected
                                    ? colors.onAccentSoft
                                    : colors.ink,
                              ),
                            ),
                            if (hint != null)
                              Text(
                                hint,
                                style: text.labelMedium!.copyWith(
                                  fontWeight: FontWeight.w400,
                                  color: colors.inkMuted,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
