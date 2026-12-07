import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:health/health.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// A workout as the plugin reads it.
/// A measurement as the plugin reads it.
typedef RawValue = ({num value, DateTime start, DateTime end});

typedef RawWorkout = ({
  String id,
  HealthWorkoutActivityType activity,
  DateTime start,
  DateTime end,
  int? distanceMeters,
  int? energyKcal,
  String source,
});

/// A sleep data point as the plugin reads it. [id] is the sleep session's
/// on Android, for its stages too.
typedef RawSleep = ({
  String id,
  HealthDataType type,
  DateTime start,
  DateTime end,
  String sourceId,
  String sourceName,
});

/// Thin wrapper over the `health` plugin, intents and URLs; throws.
class HealthDataSource {
  HealthDataSource({this.readsSleep = false});

  /// Whether [requestPermissions] also asks for sleep and vitals.
  final bool readsSleep;

  final _health = Health();

  // The plugin's iOS side answers this, but its Dart API does not expose it.
  static const _channel = MethodChannel('flutter_health');

  static const _steps = [HealthDataType.STEPS];

  /// What reading a workout needs. On Android the plugin also reads the
  /// distance, energy and steps recorded during each workout, so all are
  /// asked together.
  static List<HealthDataType> get _workouts =>
      defaultTargetPlatform == TargetPlatform.android
      ? const [
          HealthDataType.WORKOUT,
          HealthDataType.DISTANCE_DELTA,
          HealthDataType.TOTAL_CALORIES_BURNED,
          HealthDataType.STEPS,
        ]
      : const [HealthDataType.WORKOUT];

  static const _heartRate = [HealthDataType.HEART_RATE];

  static bool get _android => defaultTargetPlatform == TargetPlatform.android;

  /// All sleep types share one access on each platform.
  static List<HealthDataType> get _sleep => [
    _android ? HealthDataType.SLEEP_SESSION : HealthDataType.SLEEP_ASLEEP,
  ];

  /// The sleep types read. Android's sessions are read for those that have
  /// no stages.
  static List<HealthDataType> get _sleepReads => _android
      ? const [
          HealthDataType.SLEEP_SESSION,
          HealthDataType.SLEEP_ASLEEP,
          HealthDataType.SLEEP_UNKNOWN,
          HealthDataType.SLEEP_AWAKE,
          HealthDataType.SLEEP_AWAKE_IN_BED,
          HealthDataType.SLEEP_OUT_OF_BED,
          HealthDataType.SLEEP_LIGHT,
          HealthDataType.SLEEP_DEEP,
          HealthDataType.SLEEP_REM,
        ]
      : const [
          HealthDataType.SLEEP_IN_BED,
          HealthDataType.SLEEP_ASLEEP,
          HealthDataType.SLEEP_AWAKE,
          HealthDataType.SLEEP_LIGHT,
          HealthDataType.SLEEP_DEEP,
          HealthDataType.SLEEP_REM,
        ];

  /// The heart rate variability the platform records: SDNN in HealthKit,
  /// RMSSD in Health Connect.
  static HealthDataType get hrvType => _android
      ? HealthDataType.HEART_RATE_VARIABILITY_RMSSD
      : HealthDataType.HEART_RATE_VARIABILITY_SDNN;

  /// The vitals besides heart rate. Health Connect has no wrist
  /// temperature.
  static List<HealthDataType> get _vitals => [
    hrvType,
    HealthDataType.RESPIRATORY_RATE,
    HealthDataType.BLOOD_OXYGEN,
    if (!_android) HealthDataType.SLEEP_WRIST_TEMPERATURE,
  ];

  /// iOS: false on devices without HealthKit, e.g. older iPads. Throws
  /// [MissingPluginException] if the plugin drops the method.
  Future<bool> isHealthKitAvailable() async =>
      await _channel.invokeMethod<bool>('checkIfHealthDataAvailable') ?? false;

  /// Android: null when the status could not be read.
  Future<HealthConnectSdkStatus?> healthConnectStatus() =>
      _health.getHealthConnectSdkStatus();

  /// Null when the platform does not tell (iOS read access). Throws
  /// [UnsupportedError] on Android without a working Health Connect.
  Future<bool?> hasStepsPermission() => _health.hasPermissions(_steps);

  /// Null when the platform does not tell (iOS read access). Throws
  /// [UnsupportedError] on Android without a working Health Connect.
  Future<bool?> hasWorkoutsPermission() => _health.hasPermissions(_workouts);

  /// As [hasWorkoutsPermission], for heart rate, which a workout's average
  /// is read from but does not need.
  Future<bool?> hasHeartRatePermission() => _health.hasPermissions(_heartRate);

  /// As [hasStepsPermission], for sleep.
  Future<bool?> hasSleepPermission() => _health.hasPermissions(_sleep);

  /// As [hasHeartRatePermission], for the vitals besides heart rate.
  Future<bool?> hasVitalsPermission() => _health.hasPermissions(_vitals);

  /// Asks for steps, workouts and heart rate, and with [readsSleep] for
  /// sleep and vitals, in one sheet: iOS shows no second sheet right after
  /// the first closes. Android: whether all were granted. iOS: whether the
  /// sheet was handled.
  Future<bool> requestPermissions() =>
      _health.requestAuthorization(requestedTypes);

  /// What [requestPermissions] asks for.
  @visibleForTesting
  List<HealthDataType> get requestedTypes => [
    ...{
      ..._steps,
      ..._workouts,
      ..._heartRate,
      if (readsSleep) ...[..._sleep, ..._vitals],
    },
  ];

  /// The sleep data points that start in [start, end). Android returns none,
  /// with no error, when the read was refused; iOS 15 has no stages and
  /// returns none of them. Throws [HealthPlatformException] when the
  /// platform could not read.
  Future<List<RawSleep>> sleep(DateTime start, DateTime end) async {
    final points = await _health.getHealthDataFromTypes(
      types: _sleepReads,
      startTime: start,
      endTime: end,
    );
    return [
      for (final point in points)
        (
          id: point.uuid,
          type: point.type,
          start: point.dateFrom,
          end: point.dateTo,
          sourceId: point.sourceId,
          sourceName: point.sourceName,
        ),
    ];
  }

  /// The workouts that started in [start, end). Android returns none, with
  /// no error, when the workout read was refused. Throws
  /// [HealthPlatformException] when the platform could not read.
  Future<List<RawWorkout>> workouts(DateTime start, DateTime end) async {
    final points = await _health.getHealthDataFromTypes(
      types: const [HealthDataType.WORKOUT],
      startTime: start,
      endTime: end,
    );
    return [
      for (final point in points)
        if (point.value case final WorkoutHealthValue value)
          (
            id: point.uuid,
            activity: value.workoutActivityType,
            start: point.dateFrom,
            end: point.dateTo,
            distanceMeters: value.totalDistance,
            energyKcal: value.totalEnergyBurned,
            source: point.sourceName,
          ),
    ];
  }

  /// The measurements of [type] that start in [start, end] (HealthKit's
  /// strict start: one that began earlier is not read), in the type's
  /// default unit (blood oxygen: a fraction on iOS, percent on Android).
  /// Without access returns none, and so does wrist temperature before
  /// iOS 16, which lacks it. Throws [HealthPlatformException] when the
  /// platform could not read.
  Future<List<RawValue>> values(
    HealthDataType type,
    DateTime start,
    DateTime end,
  ) async {
    final List<HealthDataPoint> points;
    try {
      points = await _health.getHealthDataFromTypes(
        types: [type],
        startTime: start,
        endTime: end,
      );
    } on HealthException catch (e) {
      if (type != HealthDataType.SLEEP_WRIST_TEMPERATURE ||
          e.errorCode != HealthErrorCode.notSupported) {
        rethrow;
      }
      return const [];
    }
    return [
      for (final point in points)
        if (point.value case final NumericHealthValue value)
          (value: value.numericValue, start: point.dateFrom, end: point.dateTo),
    ];
  }

  /// The platform's aggregate of [start, end). Throws
  /// [HealthPlatformException] when the platform could not read.
  Future<int> totalSteps(DateTime start, DateTime end) =>
      _health.getTotalStepsInInterval(start, end);

  /// The app's own package name (Android) or bundle id (iOS).
  Future<String> packageName() async =>
      (await PackageInfo.fromPlatform()).packageName;

  /// Starts an Android activity for [action]; throws [PlatformException]
  /// when no activity handles it.
  Future<void> launchAndroidAction(
    String action, {
    Map<String, dynamic>? arguments,
  }) => AndroidIntent(action: action, arguments: arguments).launch();

  /// Opens the Play Store's Health Connect page with its onboarding, as the
  /// plugin's own `installHealthConnect` does, but reports a missing Play
  /// Store as [PlatformException] instead of ignoring it.
  Future<void> openHealthConnectInStore() => const AndroidIntent(
    action: 'android.intent.action.VIEW',
    data:
        'market://details?id=com.google.android.apps.healthdata'
        '&url=healthconnect%3A%2F%2Fonboarding',
    package: 'com.android.vending',
  ).launch();

  /// Whether something opened [url].
  Future<bool> openUrl(Uri url) =>
      launchUrl(url, mode: LaunchMode.externalApplication);
}
