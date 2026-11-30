import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late List<String> taps;

  Widget dot(String name) => TapBand(
    child: GestureDetector(
      onTap: () => taps.add(name),
      child: const SizedBox.square(
        dimension: 12,
        child: ColoredBox(color: Colors.black),
      ),
    ),
  );

  Future<void> pump(WidgetTester tester, Widget child) {
    taps = [];
    return tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: Scaffold(
          body: TapBandArea(
            child: SizedBox.expand(child: Center(child: child)),
          ),
        ),
      ),
    );
  }

  testWidgets('a touch near a small control takes it', (tester) async {
    await pump(tester, dot('a'));
    final centre = tester.getCenter(find.byType(TapBand));
    await tester.tapAt(centre + const Offset(18, 0));
    await tester.tapAt(centre + const Offset(0, -18));
    await tester.tapAt(centre + const Offset(30, 0));
    expect(taps, ['a', 'a']);
  });

  testWidgets('where two bands overlap, the nearer control takes it', (
    tester,
  ) async {
    await pump(
      tester,
      Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 16,
        children: [dot('a'), dot('b')],
      ),
    );
    final a = tester.getRect(find.byType(TapBand).at(0));
    final b = tester.getRect(find.byType(TapBand).at(1));
    await tester.tapAt(a.centerRight + const Offset(4, 0));
    await tester.tapAt(b.centerLeft - const Offset(4, 0));
    expect(taps, ['a', 'b']);
  });

  testWidgets('a control cut by a clip keeps only what is drawn', (
    tester,
  ) async {
    await pump(
      tester,
      SizedBox(
        width: 100,
        height: 6,
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.topCenter,
            maxHeight: 12,
            child: Center(child: dot('a')),
          ),
        ),
      ),
    );
    final clip = tester.getRect(find.byType(ClipRect));
    await tester.tapAt(clip.center + const Offset(14, 0));
    expect(taps, isEmpty);
    await tester.tapAt(clip.center);
    expect(taps, ['a']);
  });

  testWidgets('TapBandIconButton keeps its box and takes the full band', (
    tester,
  ) async {
    await pump(
      tester,
      TapBandIconButton(
        width: 24,
        height: 24,
        button: ForgeIconButton(
          icon: ForgeIcons.close,
          label: 'Remove',
          onPressed: () => taps.add('remove'),
        ),
      ),
    );
    expect(tester.getSize(find.byType(TapBand)), const Size(24, 24));
    await tester.tapAt(
      tester.getCenter(find.byType(TapBand)) + const Offset(0, 20),
    );
    expect(taps, ['remove']);
  });
}
