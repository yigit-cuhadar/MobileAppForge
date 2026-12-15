import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_analytics/forge_analytics.dart';
import 'package:go_router/go_router.dart';

void main() {
  late GoRouter router;
  late List<String> logged;
  late ScreenViews views;
  late StatefulNavigationShell tabs;

  GoRoute page(
    String? screen,
    String path, {
    List<RouteBase> routes = const [],
  }) {
    final route = GoRoute(
      path: path,
      builder: (_, state) => Text(state.uri.path),
      routes: routes,
    );
    return screen == null ? route : namedScreen(screen, route);
  }

  Future<void> start(WidgetTester tester) async {
    router = GoRouter(
      initialLocation: '/home',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (_, _, shell) => tabs = shell,
          branches: [
            StatefulShellBranch(
              routes: [
                page('home', '/home', routes: [page('detail', 'detail/:id')]),
              ],
            ),
            StatefulShellBranch(routes: [page('search', '/search')]),
          ],
        ),
        page('settings', '/settings'),
        page(null, '/unnamed'),
      ],
    );
    logged = [];
    views = ScreenViews(router, logged.add);
    await tester.pumpWidget(
      WidgetsApp.router(color: const Color(0xFF000000), routerConfig: router),
    );
    await tester.pumpAndSettle();
  }

  tearDown(() {
    views.dispose();
    router.dispose();
  });

  Future<void> go(WidgetTester tester, String location) async {
    router.go(location);
    await tester.pumpAndSettle();
  }

  String? inFront() =>
      screenInFront(router.routerDelegate.currentConfiguration)?.name;

  testWidgets('names the screen in front, a tab switch and a pushed page '
      'included', (tester) async {
    await start(tester);

    expect(inFront(), 'home');
    unawaited(router.push('/home/detail/1'));
    await tester.pumpAndSettle();
    expect(inFront(), 'detail');
    await go(tester, '/search');
    expect(inFront(), 'search');
    // Back to the first tab, at the page it was left on.
    tabs.goBranch(0);
    await tester.pumpAndSettle();
    expect(inFront(), 'detail');
    await go(tester, '/settings');
    expect(inFront(), 'settings');
    await go(tester, '/unnamed');
    expect(inFront(), isNull);
  });

  testWidgets('logs each page that comes in front, once', (tester) async {
    await start(tester);
    unawaited(router.push('/home/detail/1'));
    await tester.pumpAndSettle();
    // Another page of the same screen.
    unawaited(router.push('/home/detail/2'));
    await tester.pumpAndSettle();
    router.pop();
    await tester.pumpAndSettle();
    await go(tester, '/search');
    // Rebuilding the same page logs nothing.
    router.refresh();
    await tester.pumpAndSettle();

    expect(logged, ['home', 'detail', 'detail', 'detail', 'search']);
  });

  testWidgets('a route without a name logs nothing', (tester) async {
    await start(tester);
    await go(tester, '/unnamed');
    await go(tester, '/settings');

    expect(logged, ['home', 'settings']);
  });

  testWidgets('logs nothing once disposed', (tester) async {
    await start(tester);
    views.dispose();
    await go(tester, '/settings');

    expect(logged, ['home']);
  });
}
