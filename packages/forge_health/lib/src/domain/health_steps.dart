import 'package:forge_core/forge_core.dart';

import 'health_models.dart';
import 'sleep_models.dart';

/// The longest range [HealthSteps.dailySteps] and [HealthSteps.workouts]
/// read at once.
const maxStepDays = 366;

/// Step counts, workouts, sleep and vitals from the platform health store,
/// read only. Each has its own access, asked for together. Failures are
/// [HealthFailure] (no usable store), [PermissionFailure] (Android: read
/// access missing), [ValidationFailure] or [UnknownFailure].
abstract interface class HealthSteps {
  Future<Result<HealthAvailability>> availability();

  Future<Result<HealthPermission>> permission();

  /// Shows the platform's permission sheet for steps, workouts and heart
  /// rate, and sleep and vitals where the module reads sleep, when it still
  /// can, then returns the outcome for steps. iOS shows it only the first
  /// time, so calling this whenever steps are first needed is harmless
  /// there. [workoutsPermission] and [sleepPermission] tell the rest.
  Future<Result<HealthPermission>> requestPermission();

  /// Steps of the local calendar day containing [day]; the current day
  /// counts up to now.
  Future<Result<int>> stepsOn(DateTime day);

  /// One entry per local calendar day from [first] to [last] inclusive,
  /// oldest first, days without data as zero. Times of day are ignored.
  /// At most [maxStepDays] days.
  /// Android reads only 30 days before the permission was first granted.
  Future<Result<List<DailySteps>>> dailySteps(DateTime first, DateTime last);

  /// Read access to workouts, asked for by [requestPermission].
  Future<Result<HealthPermission>> workoutsPermission();

  /// The workouts that started on the local calendar days from [first] to
  /// [last] inclusive, oldest first. At most [maxStepDays] days.
  Future<Result<List<HealthWorkout>>> workouts(DateTime first, DateTime last);

  /// Read access to sleep, asked for by [requestPermission] where the module
  /// reads sleep.
  Future<Result<HealthPermission>> sleepPermission();

  /// Every source's sleep samples that start in `[start, end)`, oldest
  /// first. iOS without access, like a store without sleep, returns none.
  Future<Result<List<SleepSample>>> sleepSamples(DateTime start, DateTime end);

  /// The vitals of `[start, end]`, such as a night's: the measurements that
  /// start in it (iOS reads by start time), and the wrist temperature
  /// samples that overlap it. Vitals need no access of their own: without
  /// it, or on a platform without one, that value is null.
  Future<Result<SleepVitals>> vitals(DateTime start, DateTime end);

  /// Where the user fixes access: the Health Connect settings, the store
  /// page when Health Connect is [HealthAvailability.notInstalled], or the
  /// app's page in iOS Settings.
  Future<Result<void>> openSettings();
}
