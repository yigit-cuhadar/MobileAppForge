/// The foundation every app and forge package builds on: the service
/// locator, [Result] and [Failure], the [UseCase] contract, logging, the
/// [Telemetry] interface and a few small helpers. Pure Dart, no Firebase.
///
/// ## Wiring
///
/// [sl] is the app-wide `GetIt`. Each feature has one [FeatureModule];
/// the app's `bootstrap` calls [registerModules] once with all of them,
/// after registering the [AppEnv] and the [Telemetry] that forge_firebase's
/// `initFirebase` returned (`sl.registerSingleton<Telemetry>`). Only
/// modules and pages that create cubits read [sl].
///
/// ## Main pieces
///
/// - [Result] is [Ok] or [Err] with a [Failure] ([NetworkFailure],
///   [AuthFailure], [PermissionFailure], [NotFoundFailure],
///   [ValidationFailure], [UnknownFailure]). Repositories wrap every data
///   source call in [guard], usually with forge_firebase's
///   `mapFirebaseError` as its mapper; a thrown [Failure] passes through
///   as it is, anything else is logged and mapped.
/// - [UseCase] with [NoParams] is one business action; cubits call use
///   cases, never repositories. `Equatable` is re-exported for states and
///   entities.
/// - [Log] writes to the developer log; `initFirebase` sets [Log.onError]
///   so [Log.e] with an error reaches Crashlytics.
/// - [Telemetry]: analytics and crash reporting that follow one user's
///   consent answer ([Telemetry.follow], [Telemetry.apply],
///   [Telemetry.forget]).
/// - [UserStreamFollower] follows a per-user stream for whoever is signed
///   in; [RetryingListener] listens to a stream again after errors, with
///   backoff.
/// - [isAppLink] checks an in-app path (the same rule as forge_functions'
///   `isAppLink`), [newRequestId] makes an id for a callable that acts once
///   per id, and [cutToLength] and [dropLastCharacter] cut text without
///   splitting a surrogate pair, counted as Firestore rules count it.
///
/// No setup outside Dart.
library;

export 'package:equatable/equatable.dart';

export 'src/app_link.dart';
export 'src/di.dart';
export 'src/env.dart';
export 'src/failure.dart';
export 'src/log.dart';
export 'src/request_id.dart';
export 'src/result.dart';
export 'src/retrying_listener.dart';
export 'src/telemetry.dart';
export 'src/text_length.dart';
export 'src/use_case.dart';
export 'src/user_stream_follower.dart';
