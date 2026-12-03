import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:forge_ui/src/widgets/busy_ring.dart';

void main() {
  Future<void> pump(WidgetTester tester, ForgeAppBar bar) => tester.pumpWidget(
    MaterialApp(
      theme: ForgeTheme.light(),
      home: Scaffold(appBar: bar),
    ),
  );

  Future<void> push(
    WidgetTester tester, {
    bool fullscreenDialog = false,
    bool back = true,
  }) async {
    await pump(tester, const ForgeAppBar(title: 'Home'));
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(
            fullscreenDialog: fullscreenDialog,
            builder: (_) => Scaffold(
              appBar: ForgeAppBar(title: 'Details', back: back),
            ),
          ),
        );
    await tester.pumpAndSettle();
  }

  testWidgets('a tab root shows only its title, 52 high', (tester) async {
    await pump(tester, const ForgeAppBar(title: 'Home'));

    expect(find.text('Home'), findsOneWidget);
    expect(find.bySemanticsLabel('Back'), findsNothing);
    expect(find.bySemanticsLabel('Close'), findsNothing);
    expect(tester.getSize(find.byType(ForgeAppBar)).height, 52);
  });

  testWidgets('a pushed page shows back, which pops it', (tester) async {
    await push(tester);

    expect(find.bySemanticsLabel('Back'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Details'), findsNothing);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('a page opened over the flow shows close instead of back', (
    tester,
  ) async {
    await push(tester, fullscreenDialog: true);

    expect(find.bySemanticsLabel('Back'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Details'), findsNothing);
  });

  testWidgets('back: false shows neither back nor close on a pushed page', (
    tester,
  ) async {
    await push(tester, back: false);
    expect(find.bySemanticsLabel('Back'), findsNothing);
    expect(find.text('Details'), findsOneWidget);

    await push(tester, fullscreenDialog: true, back: false);
    expect(find.bySemanticsLabel('Close'), findsNothing);
  });

  testWidgets('the title stays centred beside a wide action', (tester) async {
    await pump(
      tester,
      ForgeAppBar(
        title: 'Details',
        actions: [ForgeAppBarAction.text(label: 'Save all', onPressed: () {})],
      ),
    );

    expect(
      tester.getCenter(find.text('Details')).dx,
      tester.getCenter(find.byType(ForgeAppBar)).dx,
    );
  });

  testWidgets('a text action fades to 40% and ignores taps while off', (
    tester,
  ) async {
    await pump(
      tester,
      const ForgeAppBar(
        title: 'New item',
        actions: [ForgeAppBarAction.text(label: 'Save', onPressed: null)],
      ),
    );

    final opacity = tester.widget<Opacity>(
      find.ancestor(of: find.text('Save'), matching: find.byType(Opacity)),
    );
    expect(opacity.opacity, 0.4);
    expect(
      tester.widget<TextButton>(find.byType(TextButton)).onPressed,
      isNull,
    );
  });

  testWidgets('an icon action fires and carries its count', (tester) async {
    var taps = 0;
    await pump(
      tester,
      ForgeAppBar(
        title: 'Item list',
        actions: [
          ForgeAppBarAction.icon(
            icon: ForgeIcons.tune,
            label: 'Filters',
            count: 2,
            onPressed: () => taps++,
          ),
        ],
      ),
    );

    expect(find.text('2'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Filters')),
      isSemantics(
        label: 'Filters',
        value: '2',
        isButton: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    await tester.tap(find.bySemanticsLabel('Filters'));
    expect(taps, 1);
  });

  testWidgets('an icon action keeps its ink inside a 44px circle', (
    tester,
  ) async {
    await pump(
      tester,
      ForgeAppBar(
        title: 'Item list',
        actions: [
          ForgeAppBarAction.icon(
            icon: ForgeIcons.tune,
            label: 'Filters',
            onPressed: () {},
          ),
        ],
      ),
    );

    final ink = tester.widget<InkResponse>(
      find.descendant(
        of: find.byType(ForgeAppBarAction),
        matching: find.byType(InkResponse),
      ),
    );
    expect(ink.containedInkWell, isTrue);
    expect(ink.customBorder, const CircleBorder());
  });

  testWidgets('a toggled icon is ink-muted outline off and filled accent on', (
    tester,
  ) async {
    Future<ForgeIcon> pumpToggled(bool on) async {
      await pump(
        tester,
        ForgeAppBar(
          title: 'Item',
          actions: [
            ForgeAppBarAction.icon(
              icon: ForgeIcons.star,
              label: 'Favourite',
              toggled: on,
              onPressed: () {},
            ),
          ],
        ),
      );
      return tester.widget<ForgeIcon>(find.byType(ForgeIcon));
    }

    final colors = ForgeTheme.light().extension<ForgeStyle>()!.colors;
    final off = await pumpToggled(false);
    expect((off.color, off.filled), (colors.inkMuted, false));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Favourite')),
      isSemantics(
        label: 'Favourite',
        isButton: true,
        isEnabled: true,
        hasTapAction: true,
        hasToggledState: true,
        isToggled: false,
      ),
    );

    final on = await pumpToggled(true);
    expect((on.color, on.filled), (colors.accent, true));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Favourite')),
      isSemantics(
        label: 'Favourite',
        isButton: true,
        isEnabled: true,
        hasTapAction: true,
        hasToggledState: true,
        isToggled: true,
      ),
    );
  });

  testWidgets('without a count there is no badge', (tester) async {
    await pump(
      tester,
      ForgeAppBar(
        title: 'Item',
        actions: [
          ForgeAppBarAction.icon(
            icon: ForgeIcons.moreVert,
            label: 'More',
            onPressed: () {},
          ),
        ],
      ),
    );

    expect(find.byType(Text), findsOneWidget);
  });

  group('value form', () {
    ForgeAppBar bar({
      VoidCallback? onLeading,
      VoidCallback? onAction,
      bool loading = false,
    }) => ForgeAppBar.value(
      leading: ForgeAppBarAction.icon(
        icon: ForgeIcons.expandMore,
        label: 'Minimise',
        onPressed: onLeading,
      ),
      title: 'Push',
      subtitle: 'Exercise 1 of 6',
      value: '24:16',
      actions: [
        ForgeButton(
          label: 'Done',
          size: ForgeButtonSize.small,
          loading: loading,
          onPressed: onAction,
        ),
        ForgeAppBarAction.icon(
          icon: ForgeIcons.moreHoriz,
          label: 'More',
          onPressed: () {},
        ),
      ],
    );

    testWidgets('puts the title over its subtitle, then the value, then '
        'the actions', (tester) async {
      await pump(tester, bar());

      final title = tester.getRect(find.text('Push'));
      final subtitle = tester.getRect(find.text('Exercise 1 of 6'));
      final value = tester.getRect(find.text('24:16'));
      final done = tester.getRect(find.text('Done'));
      final more = tester.getRect(find.byType(ForgeAppBarAction).last);
      expect(subtitle.top, greaterThanOrEqualTo(title.bottom));
      expect(subtitle.left, title.left);
      expect(value.left, greaterThan(title.right));
      expect(done.left, greaterThan(value.right));
      expect(more.left, greaterThan(done.right));
      expect(tester.getSize(find.byType(ForgeAppBar)).height, 52);
      final style = tester.widget<Text>(find.text('24:16')).style!;
      expect(style.fontSize, 17);
      expect(style.fontWeight, FontWeight.w600);
    });

    testWidgets('the subtitle is optional', (tester) async {
      await pump(
        tester,
        ForgeAppBar.value(
          leading: ForgeAppBarAction.icon(
            icon: ForgeIcons.expandMore,
            label: 'Minimise',
            onPressed: () {},
          ),
          title: 'Push',
          value: '24:16',
        ),
      );

      expect(find.text('Push'), findsOneWidget);
      expect(find.text('24:16'), findsOneWidget);
    });

    testWidgets('the leading icon and the action fire', (tester) async {
      var leading = 0;
      var action = 0;
      await pump(
        tester,
        bar(onLeading: () => leading++, onAction: () => action++),
      );

      await tester.tap(find.bySemanticsLabel('Minimise'));
      await tester.tap(find.text('Done'));
      expect(leading, 1);
      expect(action, 1);
    });

    testWidgets('a loading action ignores taps', (tester) async {
      var action = 0;
      await pump(tester, bar(onAction: () => action++, loading: true));

      expect(find.byType(BusyRing), findsOneWidget);
      await tester.tap(find.text('Done'), warnIfMissed: false);
      expect(action, 0);
    });
  });

  testWidgets('status bar icons contrast with the ground', (tester) async {
    for (final (theme, expected) in [
      (ForgeTheme.light(), Brightness.dark),
      (ForgeTheme.dark(), Brightness.light),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(appBar: ForgeAppBar(title: 'Home')),
        ),
      );
      await tester.pumpAndSettle();
      final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
        find.descendant(
          of: find.byType(ForgeAppBar),
          matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
        ),
      );
      expect(region.value.statusBarIconBrightness, expected);
    }
  });
}
