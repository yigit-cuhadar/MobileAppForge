import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

/// A card of [height] titled [title].
Widget _card(String title, double height) => SurfaceCard(
  child: SizedBox(
    height: height,
    child: Align(alignment: AlignmentDirectional.topStart, child: Text(title)),
  ),
);

/// [child] on a page whose side safe area is [inset] wide, at the end.
Widget _page(BuildContext context, {required Widget child}) {
  final inset = context.knobs.double.slider(
    label: 'Side safe area',
    initialValue: 84,
    max: 120,
  );
  final media = MediaQuery.of(context);
  return MediaQuery(
    data: media.copyWith(padding: media.padding.copyWith(right: inset)),
    child: Scaffold(
      appBar: const ForgeAppBar(title: 'Page title'),
      body: child,
    ),
  );
}

@widgetbook.UseCase(name: 'One column', type: PageBody)
Widget pageBody(BuildContext context) => _page(
  context,
  child: PageBody(
    child: ListView(
      padding: const EdgeInsets.all(Gap.md),
      children: [
        _card('Section title', 120),
        const SizedBox(height: Gap.sm),
        _card('Section title', 80),
      ],
    ),
  ),
);

@widgetbook.UseCase(name: 'Cards', type: CardColumns)
Widget cardColumns(BuildContext context) => _page(
  context,
  child: PageBody(
    wide: true,
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(Gap.md),
      child: CardColumns(
        children: [
          _card('Card 1', 120),
          _card('Card 2', 220),
          _card('Card 3', 80),
          _card('Card 4', 100),
        ],
      ),
    ),
  ),
);
