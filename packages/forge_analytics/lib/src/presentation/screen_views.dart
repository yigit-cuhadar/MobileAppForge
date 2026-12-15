import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// The screen name each route shows, for screen views.
final _screens = Expando<String>('screen');

/// Names the [screen] that [route] shows in screen views, and returns
/// [route]. Several routes may show the same screen.
GoRoute namedScreen(String screen, GoRoute route) {
  _screens[route] = screen;
  return route;
}

/// The screen in front in [stack]: the [namedScreen] of its top page's
/// route, inside the tab in front of a [StatefulShellRoute] too, and that
/// page's key, which tells another page of the same screen apart. Null
/// when the route has no name. A dialog or sheet the app opens without a
/// route is not part of the stack.
({String name, LocalKey page})? screenInFront(RouteMatchList stack) {
  RouteMatch? top;
  void visit(List<RouteMatchBase> matches) {
    switch (matches.lastOrNull) {
      case final ShellRouteMatch shell:
        visit(shell.matches);
      case final RouteMatch match:
        top = match;
      case _:
    }
  }

  visit(stack.matches);
  final match = top;
  final name = match == null ? null : _screens[match.route];
  if (match == null || name == null) return null;
  return (name: name, page: match.pageKey);
}

/// Logs a screen view of [router] through [log] whenever another page
/// comes in front ([screenInFront]): a pushed or popped page, a tab
/// switch, another page of the same screen. A page whose route has no
/// [namedScreen] logs nothing. [dispose] stops it.
class ScreenViews {
  ScreenViews(this._router, this._log) {
    _router.routerDelegate.addListener(_check);
    _check();
  }

  final GoRouter _router;
  final void Function(String screen) _log;

  /// The page in front when a screen view was last logged.
  LocalKey? _shown;

  void _check() {
    final screen = screenInFront(_router.routerDelegate.currentConfiguration);
    if (screen == null || screen.page == _shown) return;
    _shown = screen.page;
    _log(screen.name);
  }

  void dispose() => _router.routerDelegate.removeListener(_check);
}
