import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<Brightness?> topIcons(WidgetTester tester, Widget page) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        builder: (context, child) => GroundStatusBar(child: child!),
        home: Scaffold(body: page),
      ),
    );
    final layer = tester.binding.renderViews.first.debugLayer!;
    return layer
        .find<SystemUiOverlayStyle>(const Offset(10, 5))
        ?.statusBarIconBrightness;
  }

  testWidgets('a page with nothing under the status bar takes the ground', (
    tester,
  ) async {
    expect(await topIcons(tester, const Text('[QUESTION]')), Brightness.dark);
  });

  testWidgets('a stage under the status bar keeps it light', (tester) async {
    expect(
      await topIcons(tester, const HeroStage(child: SizedBox.expand())),
      Brightness.light,
    );
  });

  testWidgets('a stage below the status bar leaves it to the ground', (
    tester,
  ) async {
    expect(
      await topIcons(
        tester,
        const Column(
          children: [
            SizedBox(height: 200),
            SizedBox(height: 200, child: HeroStage(child: SizedBox.expand())),
          ],
        ),
      ),
      Brightness.dark,
    );
  });
}
