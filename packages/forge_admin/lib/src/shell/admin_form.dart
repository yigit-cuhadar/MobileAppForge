import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:forge_ui/forge_ui.dart';

/// The widest an editor's form grows on a desktop screen.
const maxFormWidth = 960.0;

/// A titled card of fields.
class FormSection extends StatelessWidget {
  const FormSection({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Gap.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            for (final child in children) ...[
              const SizedBox(height: Gap.md),
              child,
            ],
          ],
        ),
      ),
    );
  }
}

/// Fields side by side, sharing the width.
class FormRow extends StatelessWidget {
  const FormRow(this.children, {super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (index, child) in children.indexed) ...[
          if (index > 0) const SizedBox(width: Gap.md),
          // The child's key, so a keyed field keeps its state when the
          // fields before it come and go.
          Expanded(key: child.key, child: child),
        ],
      ],
    );
  }
}

/// The problems of one field, under it.
class FieldProblems extends StatelessWidget {
  const FieldProblems(this.messages, {super.key});

  final List<String> messages;

  @override
  Widget build(BuildContext context) {
    if (messages.isEmpty) return const SizedBox.shrink();
    final style = TextStyle(color: Theme.of(context).colorScheme.error);
    return Padding(
      padding: const EdgeInsets.only(top: Gap.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [for (final message in messages) Text(message, style: style)],
      ),
    );
  }
}

class TextInput extends StatelessWidget {
  const TextInput({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.problems = const [],
    this.enabled = true,
    this.multiline = false,
  });

  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final List<String> problems;
  final bool enabled;

  /// Grows with the text instead of scrolling it on one line.
  final bool multiline;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          initialValue: value,
          enabled: enabled,
          maxLines: multiline ? null : 1,
          decoration: InputDecoration(labelText: label),
          onChanged: onChanged,
        ),
        FieldProblems(problems),
      ],
    );
  }
}

/// A whole number; anything else reads as unset, which the rules report.
class NumberInput extends StatelessWidget {
  const NumberInput({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.problems = const [],
  });

  final String label;
  final int? value;
  final ValueChanged<int?> onChanged;
  final List<String> problems;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          initialValue: value?.toString() ?? '',
          decoration: InputDecoration(labelText: label),
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (text) => onChanged(int.tryParse(text)),
        ),
        FieldProblems(problems),
      ],
    );
  }
}
