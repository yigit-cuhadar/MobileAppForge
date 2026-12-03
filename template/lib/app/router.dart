import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
// functions:start
import 'package:forge_account/forge_account.dart';
// functions:end
import 'package:forge_auth/forge_auth.dart';
import 'package:forge_support/forge_support.dart';
import 'package:go_router/go_router.dart';

// functions:start
import '../features/account/presentation/delete_account.dart';
// functions:end
import '../features/account/presentation/settings_page.dart';
import '../features/feedback/feedback_module.dart';
import '../features/home/presentation/home_page.dart';

abstract final class Routes {
  static const splash = '/splash';
  static const auth = '/auth';
  static const home = '/';
  static const settings = '/settings';
  static const feedback = '$settings/feedback';
  // functions:start
  static const accountDelete = '$settings/delete';
  // functions:end
}

/// All routes live here. Signed-out users only ever see [Routes.auth].
GoRouter buildRouter(AuthCubit auth) {
  return GoRouter(
    initialLocation: Routes.splash,
    refreshListenable: _StreamListenable(auth.stream),
    redirect: (context, state) {
      final atGate =
          state.matchedLocation == Routes.auth ||
          state.matchedLocation == Routes.splash;
      return switch (auth.state) {
        AuthUnknown() => Routes.splash,
        Unauthenticated() => Routes.auth,
        Authenticated() => atGate ? Routes.home : null,
      };
    },
    routes: [
      GoRoute(
        path: Routes.splash,
        // The plain ground for the moment auth takes to start; an app
        // with its own SplashScreen puts it here.
        builder: (_, _) => const Scaffold(),
      ),
      GoRoute(
        path: Routes.auth,
        // Placeholders until the app has its mark, name and legal pages.
        builder: (_, _) => AuthPage(
          mark: const Icon(Icons.apps),
          name: 'App',
          tagline: '',
          onTerms: () {},
          onPrivacy: () {},
          // Apple on Apple platforms only: elsewhere it would need a
          // Services ID.
          providers: [
            if (defaultTargetPlatform
                case TargetPlatform.iOS || TargetPlatform.macOS)
              SocialProvider.apple,
          ],
        ),
      ),
      GoRoute(path: Routes.home, builder: (_, _) => const HomePage()),
      GoRoute(
        path: Routes.settings,
        builder: (_, _) => const SettingsPage(),
        routes: [
          GoRoute(
            path: 'feedback',
            builder: (_, _) =>
                const FeedbackPage(source: FeedbackModule.settingsSource),
          ),
          // functions:start
          GoRoute(
            path: 'delete',
            builder: (_, _) =>
                const DeleteAccountPage(strings: deleteAccountStrings),
          ),
          // functions:end
        ],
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
