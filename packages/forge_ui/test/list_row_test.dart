import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:forge_ui/src/widgets/busy_ring.dart';
import 'package:forge_ui/src/widgets/forge_switch.dart' show CheckboxMark;

void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      theme: ForgeTheme.light(),
      home: Scaffold(body: Center(child: child)),
    ),
  );

  ForgePalette colors(WidgetTester tester) =>
      ForgeStyle.of(tester.element(find.byType(Scaffold))).colors;

  Color? textColor(WidgetTester tester, String text) =>
      tester.widget<Text>(find.text(text)).style?.color;

  testWidgets('a card puts one divider between each two rows', (tester) async {
    await pump(
      tester,
      const ListRowCard(
        children: [
          ListRow(title: 'One'),
          ListRow(title: 'Two'),
          ListRow(title: 'Three'),
        ],
      ),
    );

    expect(find.byType(Divider), findsNWidgets(2));
  });

  testWidgets('the sliver form builds only the rows in view', (tester) async {
    final built = <int>{};
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              ListRowCard.sliver(
                itemCount: 400,
                itemBuilder: (context, i) {
                  built.add(i);
                  return ListRow(title: 'Row $i', onTap: () => taps++);
                },
              ),
            ],
          ),
        ),
      ),
    );

    expect(built, hasLength(lessThan(30)));
    expect(
      find.byType(Divider),
      findsNWidgets(find.byType(ListRow).evaluate().length - 1),
    );
    await tester.tap(find.text('Row 0'));
    expect(taps, 1);

    await tester.scrollUntilVisible(find.text('Row 399'), 2000);
    expect(find.text('Row 399'), findsOneWidget);
    expect(find.text('Row 0'), findsNothing);
  });

  testWidgets('tapping a row calls onTap; the chevron and value show', (
    tester,
  ) async {
    var taps = 0;
    await pump(
      tester,
      ListRow(
        title: 'Units',
        value: '[VALUE]',
        end: ListRowEnd.chevron,
        onTap: () => taps++,
      ),
    );

    await tester.tap(find.text('Units'));
    expect(taps, 1);
    expect(find.text('[VALUE]'), findsOneWidget);
    expect(find.byType(ForgeIcon), findsOneWidget);
    expect(tester.getSize(find.byType(ListRow)).height, 52);
  });

  testWidgets('a long value wraps instead of overflowing at large text', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            textScaler: TextScaler.linear(3),
          ),
          child: Scaffold(
            body: ListRowCard(
              children: [
                ListRow(
                  title: 'Item title',
                  value: '[VALUE] · [VALUE]',
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a data detail has tabular figures with its note after a dot in accent',
    (tester) async {
      await pump(
        tester,
        const ListRow(
          title: 'Item title',
          detail: '3 × 6–8',
          dataDetail: true,
          detailNote: 'Note',
        ),
      );

      final context = tester.element(find.byType(ListRow));
      final style = ForgeStyle.of(context);
      final detail = tester.widget<Text>(find.text('3 × 6–8 · Note'));
      expect(detail.style?.fontFeatures, style.data.fontFeatures);
      expect(detail.style?.color, style.colors.inkMuted);
      final note = (detail.textSpan! as TextSpan).children!.last as TextSpan;
      expect(note.text, 'Note');
      expect(note.style?.fontFeatures, isNull);
      expect(note.style?.color, style.colors.accent);
      expect(note.style?.fontWeight, FontWeight.w600);
    },
  );

  testWidgets('a destructive row has its title in danger', (tester) async {
    await pump(tester, const ListRow(title: 'Delete', destructive: true));

    expect(textColor(tester, 'Delete'), colors(tester).danger);
  });

  testWidgets('the info icon takes taps across a 44px square, the rest '
      'of the row opens it', (tester) async {
    var info = 0;
    var taps = 0;
    await pump(
      tester,
      SizedBox(
        width: 360,
        child: ListRow(
          title: 'Field',
          onInfo: () => info++,
          infoLabel: 'About this field',
          onTap: () => taps++,
        ),
      ),
    );

    final icon = find.byType(ForgeIcon);
    expect(tester.getSize(icon), const Size(16, 16));
    final centre = tester.getCenter(icon);
    await tester.tap(find.byType(ListRow), warnIfMissed: false);
    await tester.tapAt(centre);
    await tester.tapAt(centre + const Offset(20, 0));
    await tester.tapAt(centre + const Offset(0, -20));
    expect(info, 3);
    await tester.tapAt(centre + const Offset(40, 0));
    expect(taps, 2);
  });

  testWidgets('date box and info rows have a title-style title', (
    tester,
  ) async {
    await pump(
      tester,
      Column(
        children: [
          const ListRow(
            title: 'Dated',
            leading: ListRowDateBox(weekday: 'Thu', day: '12'),
          ),
          ListRow(title: 'Field', onInfo: () {}, infoLabel: 'About'),
          const ListRow(title: 'Plain'),
        ],
      ),
    );

    double? size(String text) =>
        tester.widget<Text>(find.text(text)).style?.fontSize;
    expect(size('Dated'), 15);
    expect(size('Field'), 15);
    expect(size('Plain'), 14);
  });

  testWidgets('a checked row reads as checked and turns accent-soft', (
    tester,
  ) async {
    await pump(tester, const ListRow(title: 'Item title', checked: true));

    expect(
      tester.getSemantics(find.byType(ListRow)),
      matchesSemantics(
        label: 'Item title',
        hasCheckedState: true,
        isChecked: true,
      ),
    );
    final material = tester.widget<Material>(
      find.descendant(
        of: find.byType(ListRow),
        matching: find.byType(Material),
      ),
    );
    expect(material.color, colors(tester).accentSoft);
    expect(textColor(tester, 'Item title'), colors(tester).onAccentSoft);
  });

  group('check', () {
    Future<void> pumpCheck(WidgetTester tester, List<bool> changes) => pump(
      tester,
      SizedBox(
        width: 300,
        child: ListRow.check(
          title: 'Item title',
          checked: true,
          onChanged: changes.add,
        ),
      ),
    );

    testWidgets('is 44px tall, nearly flush, the checkbox at its end, and '
        'untinted when ticked', (tester) async {
      await pumpCheck(tester, []);

      final row = tester.getRect(find.byType(ListRow));
      expect(row.height, 44);
      final box = tester.getRect(find.byType(CheckboxMark));
      expect(box.size, const Size.square(ForgeCheckbox.size));
      expect(row.right - box.right, Gap.xs);
      expect(tester.getRect(find.text('Item title')).left - row.left, Gap.xs);
      final material = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(ListRow),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(material.color, isNot(colors(tester).accentSoft));
      expect(textColor(tester, 'Item title'), colors(tester).ink);
    });

    testWidgets('a tap anywhere on it ticks or unticks it, read as one '
        'checkbox', (tester) async {
      final changes = <bool>[];
      await pumpCheck(tester, changes);

      expect(
        tester.getSemantics(find.byType(ListRow)),
        matchesSemantics(
          label: 'Item title',
          hasCheckedState: true,
          isChecked: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
        ),
      );
      await tester.tap(find.text('Item title'));
      await tester.tap(find.byType(CheckboxMark));
      expect(changes, [false, false]);
    });
  });

  testWidgets('a missing value shows a danger dash and the error line', (
    tester,
  ) async {
    await pump(
      tester,
      const ListRow(
        title: 'Field two',
        value: '[VALUE]',
        missing: true,
        error: 'Required to save',
      ),
    );

    expect(find.text('[VALUE]'), findsNothing);
    expect(textColor(tester, '—'), colors(tester).danger);
    expect(textColor(tester, 'Required to save'), colors(tester).danger);
  });

  testWidgets('a locked row mutes its title and detail', (tester) async {
    await pump(
      tester,
      const ListRow(title: 'Item title', detail: '[DETAIL]', locked: true),
    );

    expect(textColor(tester, 'Item title'), colors(tester).inkMuted);
    expect(textColor(tester, '[DETAIL]'), colors(tester).inkSubtle);
  });

  testWidgets('a disabled row is line-strong, takes no tap, reads disabled', (
    tester,
  ) async {
    var taps = 0;
    await pump(
      tester,
      ListRow(
        title: 'Item title',
        detail: '[DETAIL]',
        value: '[VALUE]',
        end: ListRowEnd.chevron,
        disabled: true,
        onTap: () => taps++,
      ),
    );

    for (final text in ['Item title', '[DETAIL]', '[VALUE]']) {
      expect(textColor(tester, text), colors(tester).lineStrong);
    }
    expect(
      tester.widget<ForgeIcon>(find.byType(ForgeIcon)).color,
      colors(tester).lineStrong,
    );
    await tester.tap(find.text('Item title'));
    expect(taps, 0);
    expect(
      tester.getSemantics(find.byType(ListRow)),
      matchesSemantics(
        label: 'Item title\n[DETAIL]\n[VALUE]',
        hasEnabledState: true,
        isEnabled: false,
      ),
    );
  });

  testWidgets('a busy row turns a ring', (tester) async {
    await pump(
      tester,
      const ListRow(title: 'Item title', detail: 'Unlocking…', busy: true),
    );

    expect(find.byType(BusyRing), findsOneWidget);
  });

  testWidgets('a loading row keeps its height with three skeleton bars', (
    tester,
  ) async {
    await pump(
      tester,
      const SizedBox(width: 360, child: ListRow.loading(index: 1)),
    );

    expect(find.byType(SkeletonBar), findsNWidgets(3));
    expect(tester.getSize(find.byType(ListRow)).height, 52);
    expect(
      tester.widget<SkeletonBar>(find.byType(SkeletonBar).first).widthFactor,
      0.45,
    );
  });

  testWidgets('the date box is 40 by 44', (tester) async {
    await pump(
      tester,
      const ListRow(
        title: 'Item title',
        leading: ListRowDateBox(
          weekday: 'Fri',
          day: '13',
          state: DayState.today,
        ),
      ),
    );

    expect(tester.getSize(find.byType(ListRowDateBox)), const Size(40, 44));
  });

  testWidgets('the date box takes the calendar marks', (tester) async {
    BoxDecoration look(DayState state) =>
        tester
                .widget<Container>(
                  find.descendant(
                    of: find.byWidgetPredicate(
                      (w) => w is ListRowDateBox && w.state == state,
                    ),
                    matching: find.byType(Container),
                  ),
                )
                .decoration!
            as BoxDecoration;
    await pump(
      tester,
      Column(
        children: [
          for (final state in const [
            DayState.none,
            DayState.done,
            DayState.missed,
            DayState.planned,
            DayState.today,
          ])
            ListRowDateBox(weekday: 'Mon', day: '9', state: state),
        ],
      ),
    );
    final p = colors(tester);

    expect(look(DayState.none).color, p.surfaceSunken);
    expect(look(DayState.done).color, p.accent);
    expect(look(DayState.missed).border!.top.color, p.danger);
    expect(look(DayState.planned).border, isNull);
    expect(
      find.descendant(
        of: find.byWidgetPredicate(
          (w) => w is ListRowDateBox && w.state == DayState.planned,
        ),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );
    expect(look(DayState.today).border!.top.width, 2.5);
    expect(look(DayState.today).color, p.surface);
  });

  testWidgets('dragging a handle reorders the rows in the card', (
    tester,
  ) async {
    var moved = <int>[];
    await pump(
      tester,
      SizedBox(
        width: 360,
        child: ListRowCard(
          onReorder: (from, to) => moved = [from, to],
          children: [
            for (final (i, title) in ['A', 'B', 'C'].indexed)
              ListRow(
                key: ValueKey(title),
                title: title,
                leading: ListRowDragHandle(index: i),
              ),
          ],
        ),
      ),
    );

    final handle = find.byType(ListRowDragHandle).first;
    final drag = await tester.startGesture(tester.getCenter(handle));
    await drag.moveBy(const Offset(0, 120));
    await tester.pump();
    final lifted = tester.widgetList<Material>(find.byType(Material));
    expect(lifted.every((m) => m.elevation == 0), isTrue);
    await drag.up();
    await tester.pumpAndSettle();

    expect(moved.first, 0);
    expect(moved.last, greaterThan(0));
  });

  testWidgets('the info icon is a button with its label', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(
      tester,
      SizedBox(
        width: 360,
        child: ListRow(
          title: 'Field',
          onInfo: () {},
          infoLabel: 'About this field',
        ),
      ),
    );

    expect(find.bySemanticsLabel('About this field'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('About this field')),
      matchesSemantics(
        label: 'About this field',
        isButton: true,
        hasTapAction: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('a drag handle takes drags across a 44px square', (tester) async {
    var moved = <int>[];
    await pump(
      tester,
      SizedBox(
        width: 360,
        child: ListRowCard(
          onReorder: (from, to) => moved = [from, to],
          children: [
            for (final (i, title) in ['A', 'B', 'C'].indexed)
              ListRow(
                key: ValueKey(title),
                title: title,
                leading: ListRowDragHandle(index: i),
              ),
          ],
        ),
      ),
    );

    final handle = find.byType(ListRowDragHandle).first;
    expect(tester.getSize(handle), const Size(18, 18));
    final drag = await tester.startGesture(
      tester.getCenter(handle) + const Offset(20, 20),
    );
    await drag.moveBy(const Offset(0, 120));
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();

    expect(moved.first, 0);
    expect(moved.last, greaterThan(0));
  });

  testWidgets('data title and value use the data font', (tester) async {
    await pump(
      tester,
      const ListRowCard(
        children: [
          ListRow(title: '80 × 8', detail: 'Item detail', dataTitle: true),
          ListRow(title: 'Item title', value: '[VALUE]', dataValue: true),
        ],
      ),
    );
    final data = ForgeStyle.of(tester.element(find.byType(Scaffold)))
        .data
        .fontFeatures;
    TextStyle style(String t) => tester.widget<Text>(find.text(t)).style!;

    expect(style('80 × 8').fontFeatures, data);
    expect(style('80 × 8').color, colors(tester).ink);
    expect(style('Item detail').fontFeatures, isNot(data));
    expect(style('[VALUE]').fontFeatures, data);
    expect(style('[VALUE]').color, colors(tester).inkMuted);
    expect(style('Item title').fontFeatures, isNot(data));
  });

  testWidgets('a muted row has its title in ink-muted', (tester) async {
    await pump(tester, const ListRow(title: 'Item title', muted: true));
    expect(textColor(tester, 'Item title'), colors(tester).inkMuted);
  });
}
