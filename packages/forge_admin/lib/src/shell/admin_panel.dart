import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../access/presentation/access_cubit.dart';
import '../access/presentation/access_page.dart';
import '../access/presentation/sign_in_page.dart';
import 'admin_shell.dart';

/// The pages every panel has before its menu: sign-in and the access check.
abstract final class AdminGateRoutes {
  static const signIn = '/sign-in';
  static const access = '/access';
}

/// What an app's admin panel is: its [name] in the titles ("GetWorkout"
/// reads "GetWorkout admin"), what grants the admin claim ([grantedBy], as
/// the access page names it), the [home] path an admin lands on and the
/// menu's [sections], in order.
class AdminPanel {
  const AdminPanel({
    required this.name,
    required this.grantedBy,
    required this.home,
    required this.sections,
  });

  final String name;
  final String grantedBy;
  final String home;
  final List<AdminSection> sections;
}

/// A page of the left menu: the [group] whose heading it sits under (none
/// for the first ones), its [label], a live [count] beside it, the [path]
/// it opens and the [route] that serves it with its subpages. The menu
/// lists the sections in order with a heading wherever the group changes;
/// the router serves their routes inside the menu's shell.
class AdminSection {
  const AdminSection({
    this.group,
    required this.label,
    this.count,
    required this.path,
    required this.route,
  });

  final String? group;
  final String label;

  /// Shown at the end of the entry, such as an inbox's new threads.
  final Widget? count;
  final String path;
  final RouteBase route;

  /// Whether [location] is this section's page or one of its subpages.
  bool opens(String location) =>
      location == path || location.startsWith('$path/');
}

/// Where [location] leads in [access], or null to stay. Only an admin gets
/// past the sign-in and access pages; they carry the location asked for in
/// `from`, so an admin lands there once admitted (a reload of an editor
/// comes back to it), and on [home] without one.
String? adminRedirect(
  AccessState access,
  Uri location, {
  required String home,
}) {
  final path = location.path;
  final atGate =
      path == AdminGateRoutes.signIn || path == AdminGateRoutes.access;
  final from = atGate ? location.queryParameters['from'] : location.toString();
  // Only paths of this app, never a full URL.
  final target = from != null && from.startsWith('/') && !from.startsWith('//')
      ? from
      : home;
  String gate(String gatePath) => target == home
      ? gatePath
      : Uri(path: gatePath, queryParameters: {'from': target}).toString();
  return switch (access) {
    SignedIn(isAdmin: true) => atGate ? target : null,
    SignedOut() =>
      path == AdminGateRoutes.signIn ? null : gate(AdminGateRoutes.signIn),
    _ => path == AdminGateRoutes.access ? null : gate(AdminGateRoutes.access),
  };
}

/// Every route of [panel]: the gates on their own, the sections inside the
/// menu.
GoRouter buildAdminRouter(AccessCubit access, AdminPanel panel) {
  return GoRouter(
    initialLocation: panel.home,
    refreshListenable: _StreamListenable(access.stream),
    redirect: (_, state) =>
        adminRedirect(access.state, state.uri, home: panel.home),
    routes: [
      GoRoute(path: '/', redirect: (_, _) => panel.home),
      GoRoute(
        path: AdminGateRoutes.signIn,
        builder: (_, _) => SignInPage(name: panel.name),
      ),
      GoRoute(
        path: AdminGateRoutes.access,
        builder: (_, _) => AccessPage(grantedBy: panel.grantedBy),
      ),
      ShellRoute(
        builder: (_, state, child) =>
            AdminShell(panel: panel, location: state.uri.path, child: child),
        routes: [for (final section in panel.sections) section.route],
      ),
    ],
  );
}

class _StreamListenable extends ChangeNotifier {
  _StreamListenable(Stream<Object?> stream) {
    _subscription = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<Object?> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
