/// Firebase for an app: one call that starts Firebase, App Check and
/// Crashlytics error reporting, a consent-driven forge_core `Telemetry` on
/// Analytics and Crashlytics, the Firebase error mapper and typed Firestore
/// access.
///
/// ## Wiring
///
/// No module. The main entry point awaits [initFirebase] with the
/// environment's `FirebaseOptions`, the `AppEnv` and `collectUnanswered`
/// (the same value given to forge_account's `AccountModule`), calls
/// [FirebaseTelemetry.restore] once on the result, and registers it as
/// `sl.registerSingleton<Telemetry>` before `registerModules`. A background
/// entry point calls [initFirebase] and ignores the result. Collection
/// stays off until the app applies a user's answer through the
/// `Telemetry`; prod collects only from release builds.
///
/// ## Main pieces
///
/// - [FirebaseTelemetry]: the `Telemetry` that [initFirebase] returns.
///   Events logged while the followed user's answer is not known yet are
///   held, then sent on a yes or dropped on a no.
/// - [mapFirebaseError] is the `guard(mapper:)` for Firebase SDK errors:
///   an Auth error becomes `AuthFailure` with Firebase's code (a network
///   error `NetworkFailure`); other products' codes become
///   `NetworkFailure`, `PermissionFailure`, `NotFoundFailure` or
///   `UnknownFailure`.
/// - [FirestoreCollection] is typed access to one collection, used as or
///   inside a feature's data source; it throws, and its `NotFoundFailure`
///   passes through `guard` as it is.
///
/// ## App setup
///
/// The Firebase projects and their native config files come from
/// `tools/firebase_setup.sh`. Analytics and Crashlytics are off in the
/// native config, which `tools/new_app.sh` writes: in `Info.plist`
/// `FIREBASE_ANALYTICS_COLLECTION_ENABLED` and
/// `FirebaseCrashlyticsCollectionEnabled`, in `AndroidManifest.xml`
/// `firebase_analytics_collection_enabled` and
/// `firebase_crashlytics_collection_enabled`, all false.
///
/// App Check uses App Attest (DeviceCheck below iOS 14) and Play
/// Integrity, and the debug provider in debug builds, whose token the
/// native log prints on first launch for adding in the console. Whether
/// a product rejects requests without a valid token is set per product in
/// the console. On iOS the Runner needs the
/// `com.apple.developer.devicecheck.appattest-environment` entitlement.
library;

export 'src/firebase_bootstrap.dart';
export 'src/firebase_failure.dart';
export 'src/firebase_telemetry.dart';
export 'src/firestore_collection.dart';
