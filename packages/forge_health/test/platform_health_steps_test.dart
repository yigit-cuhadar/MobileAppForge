import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_health/forge_health.dart';
import 'package:forge_health/src/data/health_data_source.dart';
import 'package:forge_health/src/data/platform_health_steps.dart';
import 'package:health/health.dart';
import 'package:mocktail/mocktail.dart';

class _MockSource extends Mock implements HealthDataSource {}

/// [values] as measurements at [at].
List<RawValue> measured(List<num> values, [DateTime? at]) => [
  for (final v in values)
    (value: v, start: at ?? DateTime(2026), end: at ?? DateTime(2026)),
];

/// Whether the test process's zone follows EU or US daylight saving time
/// (2026: March 29 and October 25, or March 8 and November 1).
/// `tools/check.sh` runs these tests again with `TZ=Europe/Berlin`.
final followsEuOrUsDst = [
  DateTime(2026, 3, 29),
  DateTime(2026, 3, 8),
].any((day) => DateTime(2026, 3, day.day + 1).difference(day).inHours == 23);

void main() {
  late _MockSource source;
  late PlatformHealthSteps repository;

  setUpAll(() {
    registerFallbackValue(DateTime(2026));
    registerFallbackValue(Uri());
  });

  setUp(() {
    source = _MockSource();
    repository = PlatformHealthSteps(source);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    Log.onError = (_, _, _) {};
    when(source.hasStepsPermission).thenAnswer((_) async => true);
    when(source.hasWorkoutsPermission).thenAnswer((_) async => true);
    when(source.hasHeartRatePermission).thenAnswer((_) async => true);
    when(source.isHealthKitAvailable).thenAnswer((_) async => true);
    when(() => source.readsSleep).thenReturn(false);
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    Log.onError = null;
  });

  /// Answers every day's total with its day of month.
  void stepsByDayOfMonth() => when(
    () => source.totalSteps(any(), any()),
  ).thenAnswer((call) async => (call.positionalArguments[0] as DateTime).day);

  List<({DateTime start, DateTime end})> queriedDays() {
    final args = verify(() => source.totalSteps(captureAny(), captureAny()))
        .captured
        .cast<DateTime>();
    return [
      for (var i = 0; i < args.length; i += 2)
        (start: args[i], end: args[i + 1]),
    ];
  }

  group('availability', () {
    for (final (status, expected) in [
      (HealthConnectSdkStatus.sdkAvailable, HealthAvailability.available),
      (
        HealthConnectSdkStatus.sdkUnavailableProviderUpdateRequired,
        HealthAvailability.notInstalled,
      ),
      (HealthConnectSdkStatus.sdkUnavailable, HealthAvailability.unsupported),
    ]) {
      test('Health Connect $status is $expected', () async {
        when(source.healthConnectStatus).thenAnswer((_) async => status);
        expect((await repository.availability()).valueOrNull, expected);
      });
    }

    test('an unreadable Health Connect status fails', () async {
      when(source.healthConnectStatus).thenAnswer((_) async => null);
      expect(
        (await repository.availability()).failureOrNull,
        isA<UnknownFailure>(),
      );
    });

    test('iOS follows HealthKit', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(
        (await repository.availability()).valueOrNull,
        HealthAvailability.available,
      );
      when(source.isHealthKitAvailable).thenAnswer((_) async => false);
      expect(
        (await repository.availability()).valueOrNull,
        HealthAvailability.unsupported,
      );
    });

    test('iOS counts as available if the plugin drops its check', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      when(source.isHealthKitAvailable).thenThrow(MissingPluginException());
      expect(
        (await repository.availability()).valueOrNull,
        HealthAvailability.available,
      );
    });

    test('other platforms are unsupported without a plugin call', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      expect(
        (await repository.availability()).valueOrNull,
        HealthAvailability.unsupported,
      );
      verifyZeroInteractions(source);
    });
  });

  group('permission', () {
    test('Android reports granted and denied', () async {
      expect(
        (await repository.permission()).valueOrNull,
        HealthPermission.granted,
      );
      when(source.hasStepsPermission).thenAnswer((_) async => false);
      expect(
        (await repository.permission()).valueOrNull,
        HealthPermission.denied,
      );
    });

    test('iOS read access is undetermined', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      when(source.hasStepsPermission).thenAnswer((_) async => null);
      expect(
        (await repository.permission()).valueOrNull,
        HealthPermission.undetermined,
      );
    });

    test('missing Health Connect is unavailable', () async {
      when(source.hasStepsPermission).thenThrow(UnsupportedError('missing'));
      expect(
        (await repository.permission()).failureOrNull,
        isA<HealthFailure>(),
      );
    });

    test('an iOS device without HealthKit is unavailable', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      when(source.isHealthKitAvailable).thenAnswer((_) async => false);
      expect(
        (await repository.permission()).failureOrNull,
        isA<HealthFailure>(),
      );
      expect(
        (await repository.requestPermission()).failureOrNull,
        isA<HealthFailure>(),
      );
      verifyNever(source.requestPermissions);
    });

    test('other platforms are unavailable', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      expect(
        (await repository.permission()).failureOrNull,
        isA<HealthFailure>(),
      );
    });
  });

  group('requestPermission', () {
    test('Android skips the dialog when all is already granted', () async {
      expect(
        (await repository.requestPermission()).valueOrNull,
        HealthPermission.granted,
      );
      verifyNever(source.requestPermissions);
    });

    for (final missing in ['steps', 'workouts', 'heart rate']) {
      test('Android asks once when $missing is missing', () async {
        when(switch (missing) {
          'steps' => source.hasStepsPermission,
          'workouts' => source.hasWorkoutsPermission,
          _ => source.hasHeartRatePermission,
        }).thenAnswer((_) async => false);
        when(source.requestPermissions).thenAnswer((_) async => false);
        await repository.requestPermission();
        verify(source.requestPermissions).called(1);
      });
    }

    test('Android answers for steps, whatever the rest got', () async {
      when(source.hasWorkoutsPermission).thenAnswer((_) async => false);
      when(source.requestPermissions).thenAnswer((_) async => false);
      expect(
        (await repository.requestPermission()).valueOrNull,
        HealthPermission.granted,
      );

      when(source.hasStepsPermission).thenAnswer((_) async => false);
      when(source.requestPermissions).thenAnswer((_) async => true);
      expect(
        (await repository.requestPermission()).valueOrNull,
        HealthPermission.denied,
      );
    });

    test('iOS shows one sheet and stays undetermined', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      when(source.requestPermissions).thenAnswer((_) async => true);
      expect(
        (await repository.requestPermission()).valueOrNull,
        HealthPermission.undetermined,
      );
      verify(source.requestPermissions).called(1);
      verifyNever(source.hasStepsPermission);
    });

    test('a failed iOS sheet fails', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      when(source.requestPermissions).thenAnswer((_) async => false);
      expect(
        (await repository.requestPermission()).failureOrNull,
        isA<UnknownFailure>(),
      );
    });

    test('other platforms are unavailable', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      expect(
        (await repository.requestPermission()).failureOrNull,
        isA<HealthFailure>(),
      );
    });
  });

  group('reading steps', () {
    test('stepsOn reads the whole local day of any time in it', () async {
      stepsByDayOfMonth();
      final result = await repository.stepsOn(DateTime(2026, 5, 12, 15, 30));
      expect(result.valueOrNull, 12);
      expect(queriedDays(), [
        (start: DateTime(2026, 5, 12), end: DateTime(2026, 5, 13)),
      ]);
    });

    test('dailySteps ignores the times of day at both ends', () async {
      stepsByDayOfMonth();
      final result = await repository.dailySteps(
        DateTime(2026, 5, 10, 23, 59),
        DateTime(2026, 5, 12, 0, 1),
      );
      expect(result.valueOrNull, [
        DailySteps(DateTime(2026, 5, 10), 10),
        DailySteps(DateTime(2026, 5, 11), 11),
        DailySteps(DateTime(2026, 5, 12), 12),
      ]);
    });

    test('days without data are zero', () async {
      when(() => source.totalSteps(any(), any())).thenAnswer((_) async => 0);
      final result = await repository.dailySteps(
        DateTime(2026, 5, 1),
        DateTime(2026, 5, 3),
      );
      expect(result.valueOrNull!.map((d) => d.count), [0, 0, 0]);
    });

    for (final (name, first, last) in [
      ('spring forward', DateTime(2026, 3, 6), DateTime(2026, 3, 31)),
      ('fall back', DateTime(2026, 10, 24), DateTime(2026, 11, 3)),
    ]) {
      test('windows are contiguous local midnights across $name', () async {
        stepsByDayOfMonth();
        final result = await repository.dailySteps(first, last);
        final days = queriedDays();
        expect(days.first.start, first);
        expect(days.last.end, DateTime(last.year, last.month, last.day + 1));
        for (var i = 0; i < days.length; i++) {
          expect((days[i].start.hour, days[i].start.minute), (0, 0));
          if (i > 0) expect(days[i].start, days[i - 1].end);
        }
        expect(result.valueOrNull!.map((d) => d.day), days.map((d) => d.start));
      });
    }

    test('the DST change days are 23 and 25 hours long', () async {
      stepsByDayOfMonth();
      await repository.dailySteps(DateTime(2026, 3, 1), DateTime(2026, 3, 31));
      await repository.dailySteps(
        DateTime(2026, 10, 20),
        DateTime(2026, 11, 5),
      );
      final hours = queriedDays().map((d) => d.end.difference(d.start).inHours);
      expect(hours, hasLength(31 + 17));
      expect(hours.where((h) => h == 23), hasLength(1));
      expect(hours.where((h) => h == 25), hasLength(1));
      expect(hours.where((h) => h == 24), hasLength(31 + 17 - 2));
    }, skip: followsEuOrUsDst ? false : 'needs EU or US daylight saving time');

    test('reads at most five days at once', () async {
      var inFlight = 0;
      var peak = 0;
      when(() => source.totalSteps(any(), any())).thenAnswer((_) async {
        peak = ++inFlight > peak ? inFlight : peak;
        await Future<void>.delayed(Duration.zero);
        inFlight--;
        return 1;
      });
      final result = await repository.dailySteps(
        DateTime(2026, 5, 1),
        DateTime(2026, 5, 31),
      );
      expect(result.valueOrNull, hasLength(31));
      expect(peak, 5);
    });

    test('reads up to 366 days and rejects longer ranges', () async {
      when(() => source.totalSteps(any(), any())).thenAnswer((_) async => 1);
      final longest = await repository.dailySteps(
        DateTime(2027, 6, 1),
        DateTime(2028, 5, 31),
      );
      expect(longest.valueOrNull, hasLength(maxStepDays));
      clearInteractions(source);
      final tooLong = await repository.dailySteps(
        DateTime(2027, 6, 1),
        DateTime(2028, 6, 1),
      );
      expect(tooLong.failureOrNull, isA<ValidationFailure>());
      verifyNever(() => source.totalSteps(any(), any()));
    });

    test('a read without Health Connect is unavailable', () async {
      when(source.hasStepsPermission).thenThrow(UnsupportedError('missing'));
      expect(
        (await repository.stepsOn(DateTime(2026, 5, 1))).failureOrNull,
        isA<HealthFailure>(),
      );
      verifyNever(() => source.totalSteps(any(), any()));
    });

    test('a read without Android access is a permission failure', () async {
      when(source.hasStepsPermission).thenAnswer((_) async => false);
      expect(
        (await repository.dailySteps(
          DateTime(2026, 5, 1),
          DateTime(2026, 5, 3),
        )).failureOrNull,
        isA<PermissionFailure>(),
      );
      verifyNever(() => source.totalSteps(any(), any()));
    });

    test('a failed read with access granted is unknown', () async {
      stepsByDayOfMonth();
      when(() => source.totalSteps(DateTime(2026, 5, 2), any())).thenThrow(
        HealthPlatformException(
          HealthDataType.STEPS,
          PlatformException(code: 'UNAVAILABLE'),
        ),
      );
      expect(
        (await repository.dailySteps(
          DateTime(2026, 5, 1),
          DateTime(2026, 5, 3),
        )).failureOrNull,
        isA<UnknownFailure>(),
      );
    });

    test('an iOS device without HealthKit is unavailable', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      when(source.isHealthKitAvailable).thenAnswer((_) async => false);
      expect(
        (await repository.stepsOn(DateTime(2026, 5, 1))).failureOrNull,
        isA<HealthFailure>(),
      );
      verifyNever(() => source.totalSteps(any(), any()));
    });

    test('a platform error is unknown', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      when(() => source.totalSteps(any(), any()))
          .thenThrow(PlatformException(code: 'STEPS_ERROR', message: 'locked'));
      final failure = (await repository.stepsOn(DateTime(2026, 5, 1)))
          .failureOrNull;
      expect(failure, isA<UnknownFailure>());
      expect(failure!.message, 'locked');
    });

    test('a reversed range fails without reading', () async {
      final result = await repository.dailySteps(
        DateTime(2026, 5, 3),
        DateTime(2026, 5, 2, 23),
      );
      expect(result.failureOrNull, isA<ValidationFailure>());
      verifyNever(() => source.totalSteps(any(), any()));
    });

    test('other platforms are unavailable', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      expect(
        (await repository.stepsOn(DateTime(2026, 5, 1))).failureOrNull,
        isA<HealthFailure>(),
      );
    });
  });

  group('openSettings', () {
    const manage = 'android.health.connect.action.MANAGE_HEALTH_PERMISSIONS';
    const home = 'android.health.connect.action.HEALTH_HOME_SETTINGS';
    const legacy = 'androidx.health.ACTION_HEALTH_CONNECT_SETTINGS';
    final playStore = Uri.parse(
      'https://play.google.com/store/apps/details?id=com.google.android.apps.healthdata',
    );

    void healthConnect(HealthConnectSdkStatus status) =>
        when(source.healthConnectStatus).thenAnswer((_) async => status);

    void launches(Set<String> resolvable) =>
        when(
          () => source.launchAndroidAction(
            any(),
            arguments: any(named: 'arguments'),
          ),
        ).thenAnswer((call) async {
          if (!resolvable.contains(call.positionalArguments[0])) {
            throw PlatformException(code: 'error', message: 'No activity');
          }
        });

    List<Object?> launched() => verify(
      () => source.launchAndroidAction(
        captureAny(),
        arguments: captureAny(named: 'arguments'),
      ),
    ).captured;

    setUp(() {
      when(source.packageName).thenAnswer((_) async => 'com.example.app');
    });

    test('Android 14+ opens the app permission page', () async {
      healthConnect(HealthConnectSdkStatus.sdkAvailable);
      launches({manage, home, legacy});
      expect((await repository.openSettings()).isOk, isTrue);
      expect(launched(), [
        manage,
        {'android.intent.extra.PACKAGE_NAME': 'com.example.app'},
      ]);
    });

    test('falls back to the Health Connect home, then the app', () async {
      healthConnect(HealthConnectSdkStatus.sdkAvailable);
      launches({home});
      expect((await repository.openSettings()).isOk, isTrue);
      launches({legacy});
      expect((await repository.openSettings()).isOk, isTrue);
      expect(launched().whereType<String>(), [
        manage,
        home,
        manage,
        home,
        legacy,
      ]);
    });

    test('fails when no settings page opens', () async {
      healthConnect(HealthConnectSdkStatus.sdkAvailable);
      launches({});
      expect(
        (await repository.openSettings()).failureOrNull,
        isA<UnknownFailure>(),
      );
    });

    test('missing Health Connect opens the Play Store app', () async {
      healthConnect(
        HealthConnectSdkStatus.sdkUnavailableProviderUpdateRequired,
      );
      when(source.openHealthConnectInStore).thenAnswer((_) async {});
      expect((await repository.openSettings()).isOk, isTrue);
      verifyNever(() => source.openUrl(any()));
    });

    test('without the Play Store app it opens the web page', () async {
      healthConnect(
        HealthConnectSdkStatus.sdkUnavailableProviderUpdateRequired,
      );
      when(source.openHealthConnectInStore)
          .thenThrow(PlatformException(code: 'error'));
      when(() => source.openUrl(any())).thenAnswer((_) async => true);
      expect((await repository.openSettings()).isOk, isTrue);
      verify(() => source.openUrl(playStore)).called(1);

      when(() => source.openUrl(any())).thenAnswer((_) async => false);
      expect(
        (await repository.openSettings()).failureOrNull,
        isA<UnknownFailure>(),
      );
    });

    test('unsupported devices have no settings', () async {
      healthConnect(HealthConnectSdkStatus.sdkUnavailable);
      expect(
        (await repository.openSettings()).failureOrNull,
        isA<HealthFailure>(),
      );
    });

    test('iOS opens the app settings', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      when(source.isHealthKitAvailable).thenThrow(MissingPluginException());
      when(() => source.openUrl(any())).thenAnswer((_) async => true);
      expect((await repository.openSettings()).isOk, isTrue);
      verify(() => source.openUrl(Uri.parse('app-settings:'))).called(1);

      when(() => source.openUrl(any())).thenAnswer((_) async => false);
      expect(
        (await repository.openSettings()).failureOrNull,
        isA<UnknownFailure>(),
      );
    });
  });

  group('workouts', () {
    RawWorkout raw(
      String id,
      DateTime start, {
      HealthWorkoutActivityType activity = HealthWorkoutActivityType.RUNNING,
      int? distance,
      int? energy,
    }) => (
      id: id,
      activity: activity,
      start: start,
      end: start.add(const Duration(minutes: 40)),
      distanceMeters: distance,
      energyKcal: energy,
      source: '[SOURCE]',
    );

    setUp(() {
      when(() => source.values(HealthDataType.HEART_RATE, any(), any()))
          .thenAnswer((_) async => const []);
    });

    test('access is read apart from steps', () async {
      when(source.hasWorkoutsPermission).thenAnswer((_) async => false);
      expect(
        (await repository.workoutsPermission()).valueOrNull,
        HealthPermission.denied,
      );
      expect(
        (await repository.permission()).valueOrNull,
        HealthPermission.granted,
      );
    });

    test(
      'reads the whole local days, oldest first, with their values',
      () async {
        when(() => source.workouts(any(), any())).thenAnswer(
          (_) async => [
            raw(
              'b',
              DateTime(2026, 5, 11, 18),
              activity: HealthWorkoutActivityType.BIKING_STATIONARY,
            ),
            raw('a', DateTime(2026, 5, 10, 7), distance: 5200, energy: 410),
          ],
        );
        when(
          () => source.values(
            HealthDataType.HEART_RATE,
            DateTime(2026, 5, 10, 7),
            any(),
          ),
        ).thenAnswer((_) async => measured(const [140, 151, 150]));

        final result = await repository.workouts(
          DateTime(2026, 5, 10, 12),
          DateTime(2026, 5, 11, 9),
        );

        verify(
          () => source.workouts(DateTime(2026, 5, 10), DateTime(2026, 5, 12)),
        ).called(1);
        expect(result.valueOrNull, [
          HealthWorkout(
            id: 'a',
            type: HealthWorkoutType.running,
            start: DateTime(2026, 5, 10, 7),
            duration: const Duration(minutes: 40),
            distanceMeters: 5200,
            energyKcal: 410,
            averageHeartRate: 147,
            source: '[SOURCE]',
          ),
          HealthWorkout(
            id: 'b',
            type: HealthWorkoutType.cycling,
            start: DateTime(2026, 5, 11, 18),
            duration: const Duration(minutes: 40),
            source: '[SOURCE]',
          ),
        ]);
      },
    );

    test('without heart rate access the average is left out', () async {
      when(source.hasHeartRatePermission).thenAnswer((_) async => false);
      when(() => source.workouts(any(), any()))
          .thenAnswer((_) async => [raw('a', DateTime(2026, 5, 10, 7))]);

      final result = await repository.workouts(
        DateTime(2026, 5, 10),
        DateTime(2026, 5, 10),
      );
      expect(result.valueOrNull!.single.averageHeartRate, isNull);
      verifyNever(() => source.values(HealthDataType.HEART_RATE, any(), any()));
    });

    test('a failed heart rate read leaves the average out', () async {
      when(() => source.workouts(any(), any()))
          .thenAnswer((_) async => [raw('a', DateTime(2026, 5, 10, 7))]);
      when(() => source.values(HealthDataType.HEART_RATE, any(), any()))
          .thenThrow(
            HealthPlatformException(
              HealthDataType.HEART_RATE,
              PlatformException(code: 'RATE_LIMIT_EXCEEDED'),
            ),
          );

      final result = await repository.workouts(
        DateTime(2026, 5, 10),
        DateTime(2026, 5, 10),
      );
      expect(result.valueOrNull!.single.averageHeartRate, isNull);
    });

    test('a failed read is unknown', () async {
      when(() => source.workouts(any(), any())).thenThrow(
        HealthPlatformException(
          HealthDataType.WORKOUT,
          PlatformException(code: 'UNAVAILABLE'),
        ),
      );
      expect(
        (await repository.workouts(
          DateTime(2026, 5, 10),
          DateTime(2026, 5, 10),
        )).failureOrNull,
        isA<UnknownFailure>(),
      );
    });

    test('a read without Android access is a permission failure', () async {
      when(source.hasWorkoutsPermission).thenAnswer((_) async => false);
      expect(
        (await repository.workouts(
          DateTime(2026, 5, 10),
          DateTime(2026, 5, 10),
        )).failureOrNull,
        isA<PermissionFailure>(),
      );
      verifyNever(() => source.workouts(any(), any()));
    });

    test('a reversed range fails without reading', () async {
      expect(
        (await repository.workouts(
          DateTime(2026, 5, 11),
          DateTime(2026, 5, 10),
        )).failureOrNull,
        isA<ValidationFailure>(),
      );
      verifyNever(() => source.workouts(any(), any()));
    });

    test('other platforms are unavailable', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      expect(
        (await repository.workouts(
          DateTime(2026, 5, 10),
          DateTime(2026, 5, 10),
        )).failureOrNull,
        isA<HealthFailure>(),
      );
    });
  });

  group('sleep', () {
    final start = DateTime(2026, 5, 11, 18);
    final end = DateTime(2026, 5, 12, 18);

    RawSleep raw(
      HealthDataType type,
      int startHour,
      int endHour, {
      String id = 'session',
      String sourceId = '',
      String sourceName = 'com.example.watch',
    }) => (
      id: id,
      type: type,
      start: DateTime(2026, 5, 11, startHour),
      end: DateTime(2026, 5, 11, endHour),
      sourceId: sourceId,
      sourceName: sourceName,
    );

    SleepSample sample(
      SleepStage stage,
      int startHour,
      int endHour, {
      SleepSource source = const SleepSource(
        'com.example.watch',
        'com.example.watch',
      ),
    }) => SleepSample(
      source: source,
      start: DateTime(2026, 5, 11, startHour),
      end: DateTime(2026, 5, 11, endHour),
      stage: stage,
    );

    setUp(() {
      when(source.hasSleepPermission).thenAnswer((_) async => true);
    });

    test('Android maps stages and drops their staged session', () async {
      when(() => source.sleep(any(), any())).thenAnswer(
        (_) async => [
          raw(HealthDataType.SLEEP_SESSION, 20, 23),
          raw(HealthDataType.SLEEP_REM, 22, 23),
          raw(HealthDataType.SLEEP_LIGHT, 20, 21),
          raw(HealthDataType.SLEEP_DEEP, 21, 22),
          raw(HealthDataType.SLEEP_AWAKE, 19, 20),
          raw(HealthDataType.SLEEP_AWAKE_IN_BED, 23, 23),
          raw(HealthDataType.SLEEP_OUT_OF_BED, 23, 23),
          raw(HealthDataType.SLEEP_UNKNOWN, 23, 23),
          raw(HealthDataType.SLEEP_ASLEEP, 23, 23),
        ],
      );
      final result = await repository.sleepSamples(start, end);
      verify(() => source.sleep(start, end)).called(1);
      expect(result.valueOrNull, [
        sample(SleepStage.awake, 19, 20),
        sample(SleepStage.light, 20, 21),
        sample(SleepStage.deep, 21, 22),
        sample(SleepStage.rem, 22, 23),
        sample(SleepStage.awake, 23, 23),
        sample(SleepStage.awake, 23, 23),
        sample(SleepStage.asleep, 23, 23),
        sample(SleepStage.asleep, 23, 23),
      ]);
    });

    test('an Android session without stages is unstaged sleep', () async {
      when(() => source.sleep(any(), any())).thenAnswer(
        (_) async => [
          raw(HealthDataType.SLEEP_SESSION, 20, 23, id: 'plain'),
          raw(HealthDataType.SLEEP_SESSION, 19, 20, id: 'staged'),
          raw(HealthDataType.SLEEP_DEEP, 19, 20, id: 'staged'),
        ],
      );
      expect((await repository.sleepSamples(start, end)).valueOrNull, [
        sample(SleepStage.deep, 19, 20),
        sample(SleepStage.asleep, 20, 23),
      ]);
    });

    test('iOS keeps sources apart by bundle id, and in bed', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      when(() => source.sleep(any(), any())).thenAnswer(
        (_) async => [
          raw(
            HealthDataType.SLEEP_IN_BED,
            19,
            23,
            id: 'a',
            sourceId: 'com.apple.health.phone',
            sourceName: 'iPhone',
          ),
          raw(
            HealthDataType.SLEEP_LIGHT,
            20,
            23,
            id: 'b',
            sourceId: 'com.apple.health.watch',
            sourceName: 'Watch',
          ),
        ],
      );
      expect((await repository.sleepSamples(start, end)).valueOrNull, [
        sample(
          SleepStage.inBed,
          19,
          23,
          source: const SleepSource('com.apple.health.phone', 'iPhone'),
        ),
        sample(
          SleepStage.light,
          20,
          23,
          source: const SleepSource('com.apple.health.watch', 'Watch'),
        ),
      ]);
      verifyNever(source.hasSleepPermission);
    });

    test('Android without access is a permission failure', () async {
      when(source.hasSleepPermission).thenAnswer((_) async => false);
      expect(
        (await repository.sleepSamples(start, end)).failureOrNull,
        isA<PermissionFailure>(),
      );
      expect(
        (await repository.sleepPermission()).valueOrNull,
        HealthPermission.denied,
      );
      verifyNever(() => source.sleep(any(), any()));
    });

    test('iOS access is undetermined', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      when(source.hasSleepPermission).thenAnswer((_) async => null);
      expect(
        (await repository.sleepPermission()).valueOrNull,
        HealthPermission.undetermined,
      );
    });

    test('a failed read is unknown, an empty range fails', () async {
      when(() => source.sleep(any(), any())).thenThrow(
        HealthPlatformException(
          HealthDataType.SLEEP_SESSION,
          PlatformException(code: 'UNAVAILABLE'),
        ),
      );
      expect(
        (await repository.sleepSamples(start, end)).failureOrNull,
        isA<UnknownFailure>(),
      );
      expect(
        (await repository.sleepSamples(end, end)).failureOrNull,
        isA<ValidationFailure>(),
      );
    });

    test('other platforms are unavailable', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      expect(
        (await repository.sleepSamples(start, end)).failureOrNull,
        isA<HealthFailure>(),
      );
    });

    test('the request asks for sleep only where the module reads it', () async {
      when(() => source.readsSleep).thenReturn(true);
      when(source.hasVitalsPermission).thenAnswer((_) async => true);
      when(source.requestPermissions).thenAnswer((_) async => true);
      await repository.requestPermission();
      verifyNever(source.requestPermissions);

      when(source.hasSleepPermission).thenAnswer((_) async => false);
      await repository.requestPermission();
      verify(source.requestPermissions).called(1);

      when(() => source.readsSleep).thenReturn(false);
      await repository.requestPermission();
      verifyNever(source.requestPermissions);
    });
  });

  group('vitals', () {
    final start = DateTime(2026, 5, 11, 23);
    final end = DateTime(2026, 5, 12, 7);

    void values(HealthDataType type, List<num> values) =>
        when(() => source.values(type, any(), any()))
            .thenAnswer((_) async => measured(values, start));

    setUp(() {
      for (final type in [
        HealthDataType.HEART_RATE,
        HealthDataType.HEART_RATE_VARIABILITY_RMSSD,
        HealthDataType.HEART_RATE_VARIABILITY_SDNN,
        HealthDataType.RESPIRATORY_RATE,
        HealthDataType.BLOOD_OXYGEN,
        HealthDataType.SLEEP_WRIST_TEMPERATURE,
      ]) {
        values(type, const []);
      }
    });

    test('Android: lowest and mean heart rate, RMSSD, percent', () async {
      values(HealthDataType.HEART_RATE, const [61, 48, 55.4]);
      values(HealthDataType.HEART_RATE_VARIABILITY_RMSSD, const [40, 50]);
      values(HealthDataType.RESPIRATORY_RATE, const [14, 15]);
      values(HealthDataType.BLOOD_OXYGEN, const [96, 98]);
      expect(
        (await repository.vitals(start, end)).valueOrNull,
        const SleepVitals(
          lowestHeartRate: 48,
          averageHeartRate: 55,
          hrvRmssd: 45,
          respiratoryRate: 14.5,
          oxygenSaturation: 97,
        ),
      );
      verify(() => source.values(HealthDataType.HEART_RATE, start, end))
          .called(1);
      for (final type in [
        HealthDataType.HEART_RATE_VARIABILITY_SDNN,
        HealthDataType.SLEEP_WRIST_TEMPERATURE,
      ]) {
        verifyNever(() => source.values(type, any(), any()));
      }
    });

    test('iOS: SDNN, oxygen from a fraction, wrist temperature', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      values(HealthDataType.HEART_RATE_VARIABILITY_SDNN, const [62]);
      values(HealthDataType.BLOOD_OXYGEN, const [0.95, 0.97]);
      when(
        () =>
            source.values(HealthDataType.SLEEP_WRIST_TEMPERATURE, any(), any()),
      ).thenAnswer(
        (_) async => [
          // Began before the night, overlaps it.
          (value: 35.1, start: DateTime(2026, 5, 11, 22), end: end),
          (value: 35.3, start: start, end: start),
          // Before the night.
          (
            value: 30,
            start: DateTime(2026, 5, 11, 12),
            end: DateTime(2026, 5, 11, 13),
          ),
        ],
      );
      final vitals = (await repository.vitals(start, end)).valueOrNull!;
      expect(vitals.hrvSdnn, 62);
      expect(vitals.oxygenSaturation, closeTo(96, 1e-9));
      expect(vitals.wristTemperatureCelsius, closeTo(35.2, 1e-9));
      expect(vitals.hrvRmssd, isNull);
      verify(
        () => source.values(
          HealthDataType.SLEEP_WRIST_TEMPERATURE,
          DateTime(2026, 5, 11, 11),
          end,
        ),
      ).called(1);
    });

    test('nothing measured is empty', () async {
      final vitals = (await repository.vitals(start, end)).valueOrNull!;
      expect(vitals.isEmpty, isTrue);
    });

    test('a failed read is unknown', () async {
      when(() => source.values(HealthDataType.RESPIRATORY_RATE, any(), any()))
          .thenThrow(
            HealthPlatformException(
              HealthDataType.RESPIRATORY_RATE,
              PlatformException(code: 'UNAVAILABLE'),
            ),
          );
      expect(
        (await repository.vitals(start, end)).failureOrNull,
        isA<UnknownFailure>(),
      );
    });

    test('other platforms are unavailable', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      expect(
        (await repository.vitals(start, end)).failureOrNull,
        isA<HealthFailure>(),
      );
    });
  });
}
