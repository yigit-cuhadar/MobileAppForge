import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_health/src/data/health_data_source.dart';
import 'package:health/health.dart';

void main() {
  const sleepAndVitals = {
    HealthDataType.SLEEP_SESSION,
    HealthDataType.SLEEP_ASLEEP,
    HealthDataType.HEART_RATE_VARIABILITY_RMSSD,
    HealthDataType.HEART_RATE_VARIABILITY_SDNN,
    HealthDataType.RESPIRATORY_RATE,
    HealthDataType.BLOOD_OXYGEN,
    HealthDataType.SLEEP_WRIST_TEMPERATURE,
  };

  tearDown(() => debugDefaultTargetPlatformOverride = null);

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test('$platform asks for sleep and vitals only with readsSleep', () {
      debugDefaultTargetPlatformOverride = platform;
      final plain = HealthDataSource().requestedTypes;
      expect(plain, contains(HealthDataType.STEPS));
      expect(plain, contains(HealthDataType.HEART_RATE));
      expect(plain.where(sleepAndVitals.contains), isEmpty);

      final sleep = HealthDataSource(readsSleep: true).requestedTypes;
      final android = platform == TargetPlatform.android;
      expect(sleep.where(sleepAndVitals.contains).toSet(), {
        if (android) ...[
          HealthDataType.SLEEP_SESSION,
          HealthDataType.HEART_RATE_VARIABILITY_RMSSD,
        ] else ...[
          HealthDataType.SLEEP_ASLEEP,
          HealthDataType.HEART_RATE_VARIABILITY_SDNN,
          HealthDataType.SLEEP_WRIST_TEMPERATURE,
        ],
        HealthDataType.RESPIRATORY_RATE,
        HealthDataType.BLOOD_OXYGEN,
      });
      expect(sleep.toSet(), hasLength(sleep.length));
    });
  }
}
