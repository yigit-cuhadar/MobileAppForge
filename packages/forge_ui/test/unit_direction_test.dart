import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:forge_ui/src/widgets/forge_slider.dart' show SliderTrack;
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
    Widget tile(String unit, {String figure = '102'}) =>
        StatTile.figure(figure: figure, unit: unit, caption: 'Caption');

    testWidgets('right to left: a signed figure keeps its sign before it', (
      tester,
    ) async {
      await pump(tester, TextDirection.rtl, tile('kg', figure: '−2.5'));

      final number = find.text('−2.5');
      expect(
        span(tester, number, '−').$2,
        lessThanOrEqualTo(span(tester, number, '2.5').$1),
      );
      expect(
        span(tester, number).$2,
        lessThan(span(tester, find.text('kg')).$1),
      );
    });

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

  group('ForgeSlider', () {
    Widget slider() => ForgeSlider(
      label: 'Label',
      unit: 'kg',
      min: -10,
      max: 10,
      value: -5,
      onChanged: (_) {},
    );

    /// The sign, the number and the unit of [text] from left to right.
    void expectInOrder(WidgetTester tester, Finder text) {
      final sign = span(tester, text, '-');
      final number = span(tester, text, '5');
      final unit = span(tester, text, 'kg');
      expect(sign.$2, lessThanOrEqualTo(number.$1));
      expect(number.$2, lessThan(unit.$1));
    }

    testWidgets('right to left: the sign before the value, the unit after', (
      tester,
    ) async {
      await pump(tester, TextDirection.rtl, slider());

      expectInOrder(tester, find.text('-5 kg'));
    });

    testWidgets('right to left: the same order in the drag bubble', (
      tester,
    ) async {
      await pump(tester, TextDirection.rtl, slider());
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(SliderTrack.thumbKey)),
      );
      await gesture.moveBy(const Offset(30, 0));
      await tester.pump();

      final bubble = find.descendant(
        of: find.byType(SliderTrack),
        matching: find.textContaining('kg'),
      );
      expect(bubble, findsOneWidget);
      final value = tester.widget<Text>(bubble).data!;
      final paragraph = tester.renderObject<RenderParagraph>(bubble);
      final number = value.substring(0, value.indexOf(' '));
      expect(
        span(tester, bubble, number).$2,
        lessThan(span(tester, bubble, 'kg').$1),
      );
      if (number.startsWith('-')) {
        expect(
          span(tester, bubble, '-').$2,
          lessThanOrEqualTo(span(tester, bubble, number.substring(1)).$1),
        );
      }
      expect(paragraph.textDirection, TextDirection.ltr);
      await gesture.up();
    });
  });

  group('NumberPicker.ruler', () {
    Future<void> pumpRuler(
      WidgetTester tester, {
      String? unit,
      List<(String, String)> Function(double)? parts,
    }) => pump(
      tester,
      TextDirection.rtl,
      NumberPicker.ruler(
        label: 'Amount',
        unit: unit,
        parts: parts,
        min: -50,
        max: 300,
        step: 1,
        value: -5,
        onChanged: (_) {},
      ),
    );

    testWidgets('right to left: the sign before the value, the unit after', (
      tester,
    ) async {
      await pumpRuler(tester, unit: 'kg');

      final number = find.text('-5');
      expect(
        span(tester, number, '-').$2,
        lessThanOrEqualTo(span(tester, number, '5').$1),
      );
      expect(
        span(tester, number).$2,
        lessThan(span(tester, find.text('kg')).$1),
      );
    });

    testWidgets('parts that write nothing leave an empty row', (tester) async {
      await pumpRuler(tester, parts: (_) => []);

      expect(tester.takeException(), isNull);
      expect(find.byType(NumberPicker), findsOneWidget);
    });
  });

  group('ForgeDurationWheel', () {
    Future<void> pumpWheel(WidgetTester tester, TextDirection direction) =>
        tester.pumpWidget(
          MaterialApp(
            theme: ForgeTheme.light(),
            home: Directionality(
              textDirection: direction,
              child: ForgeDurationWheel.hoursMinutesSeconds(
                label: 'Duration',
                initial: const Duration(minutes: 50),
                max: const Duration(hours: 24),
                hourUnit: 'h',
                minuteUnit: 'min',
                secondUnit: 's',
                onChanged: (_) {},
              ),
            ),
          ),
        );

    for (final direction in TextDirection.values) {
      testWidgets('${direction.name}: each wheel before its unit, hours '
          'first, and read in that order', (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpWheel(tester, direction);

        final h = tester.getCenter(find.text('h')).dx;
        final min = tester.getCenter(find.text('min')).dx;
        final s = tester.getCenter(find.text('s')).dx;
        expect(h, lessThan(min));
        expect(min, lessThan(s));
        const words = DefaultMaterialLocalizations();
        expect(
          tester.semantics.simulatedAccessibilityTraversal().map(
            (node) => node.label,
          ),
          containsAllInOrder([
            words.timePickerHourLabel,
            words.timePickerMinuteLabel,
            's',
          ]),
        );
        semantics.dispose();
      });
    }
  });
}
