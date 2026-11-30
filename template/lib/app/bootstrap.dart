import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:forge_auth/forge_auth.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_device/forge_device.dart';
import 'package:forge_firebase/forge_firebase.dart';

import '../features/account/account_module.dart';
import '../features/feedback/feedback_module.dart';
import 'app.dart';

/// Composition root: every feature module is registered here.
Future<void> bootstrap(AppEnv env, FirebaseOptions options) async {
  WidgetsFlutterBinding.ensureInitialized();
  // Opt-in: a user who never answered is not collected for.
  final telemetry = await initFirebase(
    options: options,
    env: env,
    collectUnanswered: false,
  );
  // Collection stays off until the app applies an answer through telemetry.
  await telemetry.restore(null);
  sl.registerSingleton<AppEnv>(env);
  registerModules([
    const AuthModule(),
    const DeviceModule(),
    AppAccountModule(telemetry: telemetry),
    const FeedbackModule(),
  ]);
  runApp(const App());
}
