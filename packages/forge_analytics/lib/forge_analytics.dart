/// What every app logs over `Telemetry` that is not its own events.
///
/// **Screen views.** Name each [GoRoute]'s screen with [namedScreen]
/// (snake_case, e.g. `settings`); a route without one logs nothing. Create
/// [ScreenViews] with the router and `Telemetry.logScreen` (or the app's
/// own call) once the router exists, and [ScreenViews.dispose] it with the
/// app. Turn off the SDK's own screen reporting, or every app also logs a
/// screen view named after its FlutterViewController or MainActivity:
/// `FirebaseAutomaticScreenReportingEnabled` false in the Info.plist and
/// the `google_analytics_automatic_screen_reporting_enabled` meta-data
/// false in the AndroidManifest (`tools/new_app.sh` writes both).
///
/// **Account.** Create [AccountAnalytics] at start, before anything is
/// logged, e.g. as a lazy singleton whose dispose cancels it, read once
/// where the app starts. It owns the user property `account` and the
/// events `sign_up` and `login`, Google Analytics' recommended names; the
/// app registers that property as a custom dimension. [signInMethodOf]
/// names how a user signs in.
library;

export 'src/domain/sign_in_method.dart';
export 'src/presentation/account_analytics.dart';
export 'src/presentation/screen_views.dart';
