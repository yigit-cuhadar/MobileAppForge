import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(name: 'Default', type: SurfaceCard)
Widget surfaceCard(BuildContext context) => Padding(
  padding: const EdgeInsets.all(Gap.md),
  child: Align(
    alignment: Alignment.topCenter,
    child: SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Gap.xs,
        children: [
          Text('Section title', style: Theme.of(context).textTheme.titleMedium),
          Text(
            'A line of running text',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    ),
  ),
);
