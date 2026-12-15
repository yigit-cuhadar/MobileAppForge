import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _tag(
  BuildContext context,
  String label,
  ForgeTagKind kind, {
  ForgeIconData? icon,
}) => Center(
  child: ForgeTag(
    context.knobs.string(label: 'Label', initialValue: label),
    kind: kind,
    icon: icon,
  ),
);

@widgetbook.UseCase(name: 'Neutral', type: ForgeTag)
Widget neutral(BuildContext context) =>
    _tag(context, 'Custom', ForgeTagKind.neutral);

@widgetbook.UseCase(name: 'Category', type: ForgeTag)
Widget category(BuildContext context) =>
    _tag(context, 'Group A', ForgeTagKind.category);

@widgetbook.UseCase(name: 'Record', type: ForgeTag)
Widget record(BuildContext context) =>
    _tag(context, 'Best', ForgeTagKind.record);

@widgetbook.UseCase(name: 'Source', type: ForgeTag)
Widget source(BuildContext context) =>
    _tag(context, '[SOURCE]', ForgeTagKind.source);

@widgetbook.UseCase(name: 'Premium', type: ForgeTag)
Widget premium(BuildContext context) =>
    _tag(context, 'Premium', ForgeTagKind.premium);

@widgetbook.UseCase(name: 'Strong', type: ForgeTag)
Widget strong(BuildContext context) =>
    _tag(context, 'Active', ForgeTagKind.strong);

@widgetbook.UseCase(name: 'Record with an icon', type: ForgeTag)
Widget recordIcon(BuildContext context) =>
    _tag(context, 'Best', ForgeTagKind.record, icon: ForgeIcons.emojiEvents);

@widgetbook.UseCase(name: 'Plain', type: ForgeTag)
Widget plain(BuildContext context) =>
    _tag(context, 'Row 1', ForgeTagKind.plain);

Widget _change(BuildContext context, String label, bool? isGood) => Center(
  child: ChangeTag(
    context.knobs.string(label: 'Label', initialValue: label),
    isGood: isGood,
  ),
);

@widgetbook.UseCase(name: 'Good', type: ChangeTag)
Widget changeGood(BuildContext context) =>
    _change(context, '−0.6 [UNIT] in 2 weeks', true);

@widgetbook.UseCase(name: 'Bad', type: ChangeTag)
Widget changeBad(BuildContext context) =>
    _change(context, '+0.8 [UNIT] in 2 weeks', false);

@widgetbook.UseCase(name: 'Neutral', type: ChangeTag)
Widget changeNeutral(BuildContext context) =>
    _change(context, '+0.2 [UNIT] in 2 weeks', null);
