import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the stage keeps the status bar light and its notes in ink', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: const Scaffold(
          body: HeroStage(
            child: Column(
              children: [
                Text('[ON STAGE]'),
                StageNote(caption: '[CAPTION]', text: '[NOTE]'),
              ],
            ),
          ),
        ),
      ),
    );

    final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
      find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
    );
    expect(region.value.statusBarIconBrightness, Brightness.light);
    final colors = ForgeStyle.of(tester.element(find.byType(HeroStage))).colors;
    Color? color(String text) =>
        tester.renderObject<RenderParagraph>(find.text(text)).text.style?.color;
    expect(color('[ON STAGE]'), colors.onFeatured);
    expect(color('[NOTE]'), colors.ink);
    expect(color('[CAPTION]'), colors.inkMuted);
  });
}
