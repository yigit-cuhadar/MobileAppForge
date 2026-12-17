import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';

/// A text scale like Android 14's: small text grows by twice, large text by
/// 1.3, sizes between in proportion.
class _NonLinearScaler extends TextScaler {
  const _NonLinearScaler();

  @override
  double scale(double fontSize) =>
      fontSize * (2 - 0.7 * ((fontSize - 12) / 28).clamp(0.0, 1.0));

  @override
  double get textScaleFactor => 2;
}

void main() {
  late List<Object> changes;
  late List<String> locked;

  setUp(() {
    changes = [];
    locked = [];
  });

  Future<void> pump(
    WidgetTester tester, {
    bool lockThird = false,
    TextDirection direction = TextDirection.ltr,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: ForgeTheme.light(),
      builder: (context, child) =>
          Directionality(textDirection: direction, child: child!),
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 300,
            child: ForgeSegmentedControl<String>(
              segments: [
                const ForgeSegment(value: 'a', label: 'Previous'),
                const ForgeSegment(value: 'b', label: 'First'),
                ForgeSegment(
                  value: 'c',
                  label: 'Other date',
                  locked: lockThird,
                ),
              ],
              selected: 'a',
              onChanged: changes.add,
              onLocked: locked.add,
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets('tapping a segment reports its value', (tester) async {
    await pump(tester);

    await tester.tap(find.text('First'));

    expect(changes, ['b']);
  });

  testWidgets('the 36px track takes taps across a 44px band', (tester) async {
    await pump(tester);
    final band = tester.getRect(find.byType(ForgeSegmentedControl<String>));

    expect(band.height, ForgeTheme.tapMin);
    await tester.tapAt(Offset(band.right - 10, band.top + 1));

    expect(changes, ['c']);
  });

  testWidgets('right to left, a tap in the band picks the segment drawn '
      'there', (tester) async {
    await pump(tester, direction: TextDirection.rtl);
    final band = tester.getRect(find.byType(ForgeSegmentedControl<String>));

    await tester.tapAt(Offset(band.right - 10, band.top + 1));
    await tester.tapAt(Offset(band.left + 10, band.top + 1));

    expect(
      tester.getCenter(find.text('Previous')).dx,
      greaterThan(band.center.dx),
    );
    expect(changes, ['a', 'c']);
  });

  testWidgets('in an IntrinsicWidth, every segment fits the widest label', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: IntrinsicWidth(
              child: ForgeSegmentedControl<String>(
                segments: const [
                  ForgeSegment(value: 'a', label: 'A long first label'),
                  ForgeSegment(value: 'b', label: 'B'),
                ],
                selected: 'a',
                onChanged: changes.add,
              ),
            ),
          ),
        ),
      ),
    );
    final band = tester.getRect(find.byType(ForgeSegmentedControl<String>));
    final long = tester.renderObject<RenderParagraph>(
      find.text('A long first label'),
    );

    expect(long.didExceedMaxLines, isFalse);
    // Two segments of the long label and their padding, the track's inset
    // and the gap between them.
    expect(band.width, closeTo(2 * (long.size.width + 2 * Gap.sm) + 8, 1));
    await tester.tapAt(Offset(band.right - 5, band.top + 1));
    expect(changes, ['b']);
  });

  testWidgets('a locked segment shows a lock and calls onLocked instead', (
    tester,
  ) async {
    await pump(tester, lockThird: true);

    await tester.tap(find.text('Other date'));

    expect(changes, isEmpty);
    expect(locked, ['c']);
    expect(
      find.byWidgetPredicate(
        (w) => w is ForgeIcon && w.icon == ForgeIcons.lock,
      ),
      findsOneWidget,
    );
  });

  testWidgets('the chosen segment reads as selected', (tester) async {
    await pump(tester);

    expect(
      tester.getSemantics(find.text('Previous')),
      matchesSemantics(
        isButton: true,
        hasSelectedState: true,
        isSelected: true,
        isInMutuallyExclusiveGroup: true,
        hasTapAction: true,
        label: 'Previous',
      ),
    );
  });

  group('in the real font', () {
    // The test font's glyphs are square and one width in every weight.
    setUpAll(() async {
      final loader = FontLoader('packages/forge_ui/Geist');
      for (final weight in ['Medium', 'SemiBold', 'Bold']) {
        loader.addFont(
          File('fonts/Geist-$weight.ttf')
              .readAsBytes()
              .then((bytes) => ByteData.sublistView(bytes)),
        );
      }
      await loader.load();
    });

    /// [labels] in a track [width] wide, the [selected] one chosen and those
    /// in [locked] locked.
    Future<void> pumpLabels(
      WidgetTester tester,
      List<String> labels, {
      double width = 370,
      int selected = 0,
      Set<int> locked = const {},
      TextDirection direction = TextDirection.ltr,
      TextScaler scaler = TextScaler.noScaling,
      bool bold = false,
    }) => tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: scaler, boldText: bold),
          child: Directionality(textDirection: direction, child: child!),
        ),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: ForgeSegmentedControl<int>(
                segments: [
                  for (final (i, label) in labels.indexed)
                    ForgeSegment(
                      value: i,
                      label: label,
                      locked: locked.contains(i),
                    ),
                ],
                selected: selected,
                onChanged: changes.add,
                onLocked: changes.add,
              ),
            ),
          ),
        ),
      ),
    );

    Rect segment(WidgetTester tester, String label) => tester.getRect(
      find
          .ancestor(of: find.text(label), matching: find.byType(Container))
          .first,
    );

    bool cut(WidgetTester tester, String label) => tester
        .renderObject<RenderParagraph>(find.text(label))
        .didExceedMaxLines;

    /// The track's inner edges, inside its 3px inset.
    Rect track(WidgetTester tester) =>
        tester.getRect(find.byType(ForgeSegmentedControl<int>)).deflate(3);

    Widget wrap(bool intrinsic, Widget row) =>
        intrinsic ? IntrinsicHeight(child: row) : row;

    const fitting = ['2 weeks', '6 months', '1 year', 'All'];
    const finnish = ['2 viikkoa', '6 kuukautta', '1 vuosi', 'Kaikki'];

    for (final direction in TextDirection.values) {
      testWidgets('labels that fit an equal share keep equal shares '
          '(${direction.name})', (tester) async {
        await pumpLabels(
          tester,
          fitting,
          locked: {1, 2, 3},
          direction: direction,
        );
        final band = tester.getRect(find.byType(ForgeSegmentedControl<int>));
        final share = (band.width - 2 * 3 - 3 * 2) / 4;

        for (final (i, label) in fitting.indexed) {
          final rect = segment(tester, label);
          final fromStart = 3 + i * (share + 2);
          expect(rect.width, closeTo(share, 0.001));
          expect(
            direction == TextDirection.ltr
                ? rect.left - band.left
                : band.right - rect.right,
            closeTo(fromStart, 0.001),
          );
          expect(rect.height, ForgeSegmentedControl.height - 2 * 3);
          expect(cut(tester, label), isFalse);
        }
      });
    }

    testWidgets('a label too long for its share gets its width and the '
        'others share what is left evenly', (tester) async {
      await pumpLabels(tester, finnish, selected: 1);

      final widths = [
        for (final label in finnish) segment(tester, label).width,
      ];
      for (final label in finnish) {
        expect(cut(tester, label), isFalse, reason: label);
      }
      expect(widths[1], greaterThan(widths[0]));
      expect(widths[1], greaterThan(widths[3]));
      // Each segment's room beyond its label in the chosen weight is the
      // same.
      final style = Theme.of(tester.element(find.text(finnish.first)))
          .textTheme
          .bodySmall!
          .copyWith(fontWeight: FontWeight.w600);
      final spare = [
        for (final label in finnish)
          segment(tester, label).width -
              (TextPainter(
                text: TextSpan(text: label, style: style),
                textDirection: TextDirection.ltr,
              )..layout()).width,
      ];
      for (final room in spare) {
        expect(room, closeTo(spare.first, 0.01));
      }
      expect(widths.reduce((a, b) => a + b) + 3 * 2, closeTo(364, 0.01));
    });

    testWidgets('when even their own widths do not fit, the widest give up '
        'room first and the short labels stay whole', (tester) async {
      await pumpLabels(tester, finnish, width: 280, selected: 1);

      expect(cut(tester, '6 kuukautta'), isTrue);
      expect(cut(tester, '1 vuosi'), isFalse);
      expect(cut(tester, 'Kaikki'), isFalse);
      expect(tester.takeException(), isNull);
    });

    for (final direction in TextDirection.values) {
      testWidgets('a tap in the band picks the segment drawn there, up to its '
          'edges (${direction.name})', (tester) async {
        await pumpLabels(tester, finnish, selected: 1, direction: direction);
        final band = tester.getRect(find.byType(ForgeSegmentedControl<int>));

        for (final (i, label) in finnish.indexed) {
          final rect = segment(tester, label);
          changes.clear();
          await tester.tapAt(Offset(rect.left + 1, band.top + 1));
          await tester.tapAt(Offset(rect.right - 1, band.bottom - 1));
          expect(changes, [i, i], reason: label);
        }
      });
    }

    for (final (name, scaler, bold) in [
      ('bold text', TextScaler.noScaling, true),
      ('text scale 1.3', const TextScaler.linear(1.3), false),
      ('text scale 2', const TextScaler.linear(2), false),
      ('a non-linear text scale', const _NonLinearScaler(), false),
    ]) {
      testWidgets('under $name, with locks, the segments fill the track and '
          'only the widest are cut', (tester) async {
        await pumpLabels(
          tester,
          finnish,
          selected: 0,
          locked: {1, 2, 3},
          scaler: scaler,
          bold: bold,
        );

        expect(tester.takeException(), isNull);
        final widths = {
          for (final label in finnish) label: segment(tester, label).width,
        };
        expect(
          widths.values.reduce((a, b) => a + b) + 3 * 2,
          closeTo(track(tester).width, 0.01),
        );
        final cutWidths = [
          for (final label in finnish)
            if (cut(tester, label)) widths[label]!,
        ];
        final wholeWidths = [
          for (final label in finnish)
            if (!cut(tester, label)) widths[label]!,
        ];
        for (final width in cutWidths) {
          expect(width, closeTo(cutWidths.first, 0.01));
          for (final whole in wholeWidths) {
            expect(width, greaterThanOrEqualTo(whole - 0.01));
          }
        }
        if (bold) expect(cutWidths, isEmpty);
      });
    }

    for (final (name, labels) in [('en', fitting), ('fi', finnish)]) {
      for (final locked in [
        <int>{},
        {1, 2, 3},
      ]) {
        testWidgets('$name${locked.isEmpty ? '' : ', locked'}: at any width '
            'the segments hold still as the choice moves', (tester) async {
          for (var width = 140.0; width <= 420; width++) {
            List<double>? first;
            for (var selected = 0; selected < labels.length; selected++) {
              await pumpLabels(
                tester,
                labels,
                width: width,
                selected: selected,
                locked: locked,
              );
              final widths = [
                for (final label in labels) segment(tester, label).width,
              ];
              first ??= widths;
              expect(widths, first, reason: 'width $width, chosen $selected');
            }
          }
        });
      }
    }

    testWidgets('English at 370 with Premium ranges locked keeps equal shares '
        'whichever is chosen', (tester) async {
      for (var selected = 0; selected < fitting.length; selected++) {
        await pumpLabels(
          tester,
          fitting,
          selected: selected,
          // As the app's range pickers pass them: the chosen one unlocked.
          locked: {1, 2, 3}..remove(selected),
        );
        for (final label in fitting) {
          expect(segment(tester, label).width, closeTo(89.5, 0.001));
          expect(cut(tester, label), isFalse);
        }
      }
    });

    testWidgets('narrower than its insets and gaps it lays out without '
        'throwing', (tester) async {
      for (final labels in [
        ['A', 'B'],
        fitting,
      ]) {
        for (final width in const [0.0, 4.0, 10.0]) {
          await pumpLabels(tester, labels, width: width);
          expect(tester.takeException(), isNull, reason: '$labels at $width');
        }
      }
    });

    for (final intrinsic in [false, true]) {
      testWidgets('in a baseline-aligned row'
          '${intrinsic ? ' inside an IntrinsicHeight' : ''}, its labels sit on '
          "the row's baseline", (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: ForgeTheme.light(),
            home: Scaffold(
              body: wrap(
                intrinsic,
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    const Text('Range', style: TextStyle(fontSize: 48)),
                    Expanded(
                      child: ForgeSegmentedControl<int>(
                        segments: const [
                          ForgeSegment(value: 0, label: 'Week'),
                          ForgeSegment(value: 1, label: 'Month'),
                        ],
                        selected: 0,
                        onChanged: changes.add,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        double baseline(String text) {
          final paragraph = tester.renderObject<RenderParagraph>(
            find.text(text),
          );
          final painter = TextPainter(
            text: paragraph.text,
            textDirection: paragraph.textDirection,
            textScaler: paragraph.textScaler,
          )..layout();
          final distance = painter.computeDistanceToActualBaseline(
            TextBaseline.alphabetic,
          );
          painter.dispose();
          return tester.getTopLeft(find.text(text)).dy + distance;
        }

        expect(baseline('Week'), closeTo(baseline('Range'), 0.01));
        expect(baseline('Month'), closeTo(baseline('Range'), 0.01));
      });
    }
  });
}
