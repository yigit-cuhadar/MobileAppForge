import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _values = ['Option one', 'Option two', 'Option three', 'Option four'];

Widget _row({String? subtitle, String? Function(String value)? detailOf}) =>
    Padding(
      padding: const EdgeInsets.all(Gap.md),
      child: ListRowCard(
        children: [ChoiceSheet(subtitle: subtitle, detailOf: detailOf)],
      ),
    );

/// The studio's ChoiceSheet card: a [ChoiceSettingRow] and the sheet it
/// opens. Named after the card so the catalog files it under that name.
class ChoiceSheet extends StatefulWidget {
  const ChoiceSheet({super.key, this.subtitle, this.detailOf});

  final String? subtitle;
  final String? Function(String value)? detailOf;

  @override
  State<ChoiceSheet> createState() => _ChoiceSheetState();
}

class _ChoiceSheetState extends State<ChoiceSheet> {
  String _selected = _values[1];

  @override
  Widget build(BuildContext context) => ChoiceSettingRow<String>(
    title: 'Setting title',
    subtitle: widget.subtitle,
    values: _values,
    selected: _selected,
    labelOf: (value) => value,
    detailOf: widget.detailOf,
    onChanged: (value) => setState(() => _selected = value),
  );
}

@widgetbook.UseCase(name: 'Inline', type: ChoiceSheet)
Widget choiceSettingRowInline(BuildContext context) => _row();

@widgetbook.UseCase(name: 'Stacked with details', type: ChoiceSheet)
Widget choiceSettingRowStacked(BuildContext context) => _row(
  subtitle: 'A line under the title.',
  detailOf: (value) => value == _values.first ? null : '[DETAIL]',
);
