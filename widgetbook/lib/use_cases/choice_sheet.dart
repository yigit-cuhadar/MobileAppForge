import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _values = ['Option one', 'Option two', 'Option three', 'Option four'];

Widget _row({String? subtitle, String? Function(String value)? detailOf}) =>
    Padding(
      padding: const EdgeInsets.all(Gap.md),
      child: ListRowCard(
        children: [_Row(subtitle: subtitle, detailOf: detailOf)],
      ),
    );

class _Row extends StatefulWidget {
  const _Row({this.subtitle, this.detailOf});

  final String? subtitle;
  final String? Function(String value)? detailOf;

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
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

@widgetbook.UseCase(name: 'Inline', type: ChoiceSettingRow)
Widget choiceSettingRowInline(BuildContext context) => _row();

@widgetbook.UseCase(name: 'Stacked with details', type: ChoiceSettingRow)
Widget choiceSettingRowStacked(BuildContext context) => _row(
  subtitle: 'A line under the title.',
  detailOf: (value) => value == _values.first ? null : '[DETAIL]',
);
