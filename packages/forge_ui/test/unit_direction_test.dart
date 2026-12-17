import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:material_ui/material_ui.dart';

/// A figure and its unit keep their order in a right-to-left page.
void main() {
  const width = 360.0;
  const arabicUnit = 'كغ';

  Future<void> pump(
    WidgetTester tester,
    TextDirection direction,
    Widget child,
  ) => tester.pumpWidget(
    MaterialApp(
      theme: ForgeTheme.light(),
      home: Directionality(
        textDirection: direction,
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: width, child: child),
          ),
        ),
      ),
    ),
  );

  /// Where [part] of the one text [text] finds is painted, from left to
  /// right on the screen.
  (double, double) span(WidgetTester tester, Finder text, [String? part]) {
    final paragraph = tester.renderObject<RenderParagraph>(text);
    final plain = paragraph.text.toPlainText();
    final start = part == null ? 0 : plain.indexOf(part);
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(
        baseOffset: start,
        extentOffset: start + (part ?? plain).length,
      ),
    );
    final left = boxes.map((b) => b.left).reduce(min);
    final right = boxes.map((b) => b.right).reduce(max);
    return (
      paragraph.localToGlobal(Offset(left, 0)).dx,
      paragraph.localToGlobal(Offset(right, 0)).dx,
    );
  }

  group('UnitFigure', () {
    Widget figure(String unit) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [UnitFigure('102', unit: unit)],
    );
    final text = find.byType(UnitFigure);

    testWidgets('left to right: the unit after the number, at the left', (
      tester,
    ) async {
      await pump(tester, TextDirection.ltr, figure('kg'));

      final number = span(tester, text, '102');
      final unit = span(tester, text, 'kg');
      expect(number.$2, lessThanOrEqualTo(unit.$1));
      expect(number.$1, moreOrLessEquals(0, epsilon: 1));
    });

    testWidgets('right to left: the Latin unit still after the number, '
        'the pair at the right', (tester) async {
      await pump(tester, TextDirection.rtl, figure('kg'));

      final number = span(tester, text, '102');
      final unit = span(tester, text, 'kg');
      expect(number.$2, lessThanOrEqualTo(unit.$1));
      expect(unit.$2, moreOrLessEquals(width, epsilon: 1));
    });

    testWidgets('right to left: an Arabic unit at the number\'s left, '
        'read after it', (tester) async {
      await pump(tester, TextDirection.rtl, figure(arabicUnit));

      final number = span(tester, text, '102');
      final unit = span(tester, text, arabicUnit);
      expect(unit.$2, lessThanOrEqualTo(number.$1));
      expect(number.$2, moreOrLessEquals(width, epsilon: 1));
    });
  });

  group('StatTile', () {
    Widget tile(String unit) =>
        StatTile.figure(figure: '102', unit: unit, caption: 'Caption');

    testWidgets('left to right: the unit after the number, at the left', (
      tester,
    ) async {
      await pump(tester, TextDirection.ltr, tile('kg'));

      final number = span(tester, find.text('102'));
      final unit = span(tester, find.text('kg'));
      expect(number.$2, lessThan(unit.$1));
      expect(number.$1, lessThan(width / 2));
    });

    testWidgets('right to left: the Latin unit still after the number, '
        'the pair at the right', (tester) async {
      await pump(tester, TextDirection.rtl, tile('kg'));

      final number = span(tester, find.text('102'));
      final unit = span(tester, find.text('kg'));
      expect(number.$2, lessThan(unit.$1));
      expect(unit.$2, moreOrLessEquals(span(tester, find.text('Caption')).$2));
    });

    testWidgets('right to left: an Arabic unit at the number\'s left', (
      tester,
    ) async {
      await pump(tester, TextDirection.rtl, tile(arabicUnit));

      final number = span(tester, find.text('102'));
      final unit = span(tester, find.text(arabicUnit));
      expect(unit.$2, lessThan(number.$1));
      expect(
        number.$2,
        moreOrLessEquals(span(tester, find.text('Caption')).$2),
      );
    });
  });

  testWidgets('ForgeSlider: right to left, the unit after the value', (
    tester,
  ) async {
    await pump(
      tester,
      TextDirection.rtl,
      ForgeSlider(
        label: 'Label',
        unit: 'kg',
        min: 0,
        max: 200,
        value: 102,
        onChanged: (_) {},
      ),
    );

    final text = find.text('102 kg');
    expect(span(tester, text, '102').$2, lessThan(span(tester, text, 'kg').$1));
  });

  testWidgets('NumberPicker.ruler: right to left, the unit after the value', (
    tester,
  ) async {
    await pump(
      tester,
      TextDirection.rtl,
      NumberPicker.ruler(
        label: 'Amount',
        unit: 'kg',
        min: 30,
        max: 300,
        step: 1,
        value: 102,
        onChanged: (_) {},
      ),
    );

    expect(
      span(tester, find.text('102')).$2,
      lessThan(span(tester, find.text('kg')).$1),
    );
  });

  testWidgets('ForgeDurationWheel: right to left, each wheel before its '
      'unit, hours first', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: ForgeDurationWheel.hoursMinutes(
            label: 'Duration',
            initial: const Duration(minutes: 50),
            max: const Duration(hours: 24),
            hourUnit: 'h',
            minuteUnit: 'min',
            onChanged: (_) {},
          ),
        ),
      ),
    );

    expect(
      tester.getCenter(find.text('h')).dx,
      lessThan(tester.getCenter(find.text('min')).dx),
    );
  });
}
