import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

/// The sheet as [showNumberSheet] shows it, with a button to open it.
Widget _shown(
  BuildContext context, {
  required double? value,
  bool saved = false,
}) {
  Widget sheet() => NumberSheet(
    title: 'Section title',
    label: 'Label',
    unit: 'kg',
    bounds: const NumberBounds(1, 300, decimals: 1),
    error: 'Enter 1–300',
    value: value,
    clearLabel: 'Clear',
    saveLabel: 'Save',
  );
  return ColoredBox(
    color: Theme.of(context).colorScheme.scrim,
    child: Column(
      children: [
        Expanded(
          child: Center(
            child: ForgeButton(
              label: 'Open',
              onPressed: () => showNumberSheet(
                context,
                title: 'Section title',
                label: 'Label',
                unit: 'kg',
                bounds: const NumberBounds(1, 300, decimals: 1),
                error: 'Enter 1–300',
                value: value,
                clearLabel: 'Clear',
                saveLabel: 'Save',
              ),
            ),
          ),
        ),
        BottomSheet(
          onClosing: () {},
          enableDrag: false,
          builder: (_) => saved ? _Saved(child: sheet()) : sheet(),
        ),
      ],
    ),
  );
}

@widgetbook.UseCase(name: 'With a value', type: NumberSheet)
Widget numberSheetValue(BuildContext context) => _shown(context, value: 82.5);

@widgetbook.UseCase(name: 'Empty', type: NumberSheet)
Widget numberSheetEmpty(BuildContext context) => _shown(context, value: null);

@widgetbook.UseCase(name: 'Out of range', type: NumberSheet)
Widget numberSheetOutOfRange(BuildContext context) =>
    _shown(context, value: 400, saved: true);

/// Presses Save's keyboard action once the field has focus, so the sheet
/// shows what Save does with its value.
class _Saved extends StatefulWidget {
  const _Saved({required this.child});

  final Widget child;

  @override
  State<_Saved> createState() => _SavedState();
}

class _SavedState extends State<_Saved> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await WidgetsBinding.instance.endOfFrame;
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorStateOfType<EditableTextState>()
          ?.performAction(TextInputAction.done);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
