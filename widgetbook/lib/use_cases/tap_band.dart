import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

/// A compact row whose remove button is laid out 24px small; its
/// [TapBandArea] still takes touches across the 44px band.
@widgetbook.UseCase(name: 'In a compact row', type: TapBandIconButton)
Widget tapBandIconButton(BuildContext context) => Padding(
  padding: const EdgeInsets.all(Gap.md),
  child: Align(
    alignment: Alignment.topCenter,
    child: TapBandArea(
      child: SurfaceCard(
        child: Row(
          spacing: Gap.sm,
          children: [
            const Expanded(child: Text('Item title')),
            Text('[VALUE]', style: ForgeStyle.of(context).data),
            TapBandIconButton(
              width: 24,
              height: 24,
              button: ForgeIconButton(
                icon: ForgeIcons.close,
                label: 'Remove',
                onPressed: () {},
              ),
            ),
          ],
        ),
      ),
    ),
  ),
);
