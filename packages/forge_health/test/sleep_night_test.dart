import 'package:flutter_test/flutter_test.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_health/forge_health.dart';

const watch = SleepSource('com.example.watch', 'Watch');
const phone = SleepSource('com.example.phone', 'Phone');

/// A sample from [start] to [end], local times as (day of May 2026, hour,
/// minute).
SleepSample sample(
  SleepStage stage,
  (int, int, int) start,
  (int, int, int) end, {
  SleepSource source = watch,
}) => SleepSample(
  source: source,
  start: DateTime(2026, 5, start.$1, start.$2, start.$3),
  end: DateTime(2026, 5, end.$1, end.$2, end.$3),
  stage: stage,
);

/// Whether the zone springs forward on 2026-03-29 and falls back on
/// 2026-10-25, as Europe does; `tools/check.sh` runs with `TZ=Europe/Berlin`.
final followsEuDst =
    DateTime(2026, 3, 30).difference(DateTime(2026, 3, 29)).inHours == 23 &&
    DateTime(2026, 10, 26).difference(DateTime(2026, 10, 25)).inHours == 25;

void main() {
  final wake = DateTime(2026, 5, 12, 9, 30);

  test('the window runs from 18:00 the day before to 18:00 that day', () {
    final window = nightWindow(wake);
    expect(window.start, DateTime(2026, 5, 11, 18));
    expect(window.end, DateTime(2026, 5, 12, 18));
  });

  test('no sleep is no night', () {
    expect(buildNight(const [], wake), isNull);
    expect(
      buildNight([
        sample(SleepStage.awake, (11, 23, 0), (12, 7, 0)),
        sample(SleepStage.inBed, (11, 23, 0), (12, 7, 0)),
      ], wake),
      isNull,
    );
  });

  test('pieces less than an hour apart are joined', () {
    final night = buildNight([
      sample(SleepStage.light, (11, 23, 0), (12, 1, 0)),
      sample(SleepStage.awake, (12, 1, 0), (12, 1, 59)),
      sample(SleepStage.deep, (12, 1, 59), (12, 4, 0)),
      sample(SleepStage.rem, (12, 4, 0), (12, 7, 0)),
    ], wake)!;
    expect(night.source, watch);
    expect(night.start, DateTime(2026, 5, 11, 23));
    expect(night.end, DateTime(2026, 5, 12, 7));
    expect(night.samples, hasLength(4));
    expect(night.timeIn(SleepStage.light), const Duration(hours: 2));
    expect(night.timeIn(SleepStage.awake), const Duration(minutes: 59));
    expect(night.timeIn(SleepStage.deep), const Duration(hours: 2, minutes: 1));
    expect(night.timeIn(SleepStage.rem), const Duration(hours: 3));
    expect(night.asleep, const Duration(hours: 7, minutes: 1));
    expect(night.staged, night.asleep);
  });

  test('a gap of an hour or more splits; the longest run is the night', () {
    final night = buildNight([
      sample(SleepStage.light, (11, 22, 0), (12, 1, 0)),
      sample(SleepStage.awake, (12, 1, 0), (12, 2, 0)),
      sample(SleepStage.light, (12, 2, 0), (12, 6, 0)),
    ], wake)!;
    expect(night.start, DateTime(2026, 5, 12, 2));
    expect(night.end, DateTime(2026, 5, 12, 6));
    expect(night.samples, [sample(SleepStage.light, (12, 2, 0), (12, 6, 0))]);
  });

  test('awake time is kept inside the night and cut to it', () {
    final night = buildNight([
      sample(SleepStage.awake, (11, 22, 30), (11, 23, 10)),
      sample(SleepStage.light, (11, 23, 0), (12, 3, 0)),
      sample(SleepStage.light, (12, 3, 30), (12, 7, 0)),
      sample(SleepStage.awake, (12, 6, 50), (12, 8, 0)),
      sample(SleepStage.inBed, (11, 22, 30), (12, 8, 0)),
    ], wake)!;
    expect(night.samples.where((s) => s.stage == SleepStage.awake), [
      sample(SleepStage.awake, (11, 23, 0), (11, 23, 10)),
      sample(SleepStage.awake, (12, 6, 50), (12, 7, 0)),
    ]);
    expect(night.inBed, [sample(SleepStage.inBed, (11, 22, 30), (12, 8, 0))]);
    expect(night.asleep, const Duration(hours: 7, minutes: 30));
  });

  test('unstaged sleep only makes a night without stages', () {
    final night = buildNight([
      sample(SleepStage.asleep, (11, 23, 0), (12, 3, 0), source: phone),
      sample(SleepStage.asleep, (12, 3, 20), (12, 6, 30), source: phone),
    ], wake)!;
    expect(night.source, phone);
    expect(night.asleep, const Duration(hours: 7, minutes: 10));
    expect(night.staged, Duration.zero);
    expect(night.timeIn(SleepStage.asleep), night.asleep);
  });

  test('of two sources the most staged one is taken whole', () {
    final night = buildNight([
      sample(SleepStage.asleep, (11, 22, 0), (12, 8, 0), source: phone),
      sample(SleepStage.light, (11, 23, 0), (12, 2, 0)),
      sample(SleepStage.asleep, (12, 2, 0), (12, 3, 0)),
      sample(SleepStage.deep, (12, 3, 0), (12, 6, 0)),
    ], wake)!;
    expect(night.source, watch);
    expect(night.start, DateTime(2026, 5, 11, 23));
    expect(night.end, DateTime(2026, 5, 12, 6));
    expect(night.samples.every((s) => s.source == watch), isTrue);
    expect(night.asleep, const Duration(hours: 7));
    expect(night.staged, const Duration(hours: 6));
  });

  test('of unstaged sources the one with the most sleep is taken', () {
    final night = buildNight([
      sample(SleepStage.asleep, (11, 23, 0), (12, 6, 0)),
      sample(SleepStage.asleep, (11, 22, 0), (12, 7, 0), source: phone),
    ], wake)!;
    expect(night.source, phone);
  });

  test('a nap after 18:00 belongs to the next day', () {
    final nap = sample(SleepStage.asleep, (12, 18, 30), (12, 19, 30));
    final night = sample(SleepStage.light, (11, 23, 0), (12, 7, 0));
    expect(buildNight([night, nap], wake)!.samples, [night]);
    expect(buildNight([nap], wake), isNull);
    final next = buildNight([night, nap], DateTime(2026, 5, 13))!;
    expect(next.samples, [nap]);
  });

  test('sleep starting before the window is left out', () {
    expect(
      buildNight([sample(SleepStage.light, (11, 17, 0), (11, 19, 0))], wake),
      isNull,
    );
  });

  group('across daylight saving time', () {
    test('the spring night is 23 hours and pieces join by real time', () {
      final day = DateTime(2026, 3, 29);
      final window = nightWindow(day);
      expect(window.end.difference(window.start), const Duration(hours: 23));
      final night = buildNight([
        SleepSample(
          source: watch,
          start: DateTime(2026, 3, 28, 23),
          end: DateTime(2026, 3, 29, 1, 50),
          stage: SleepStage.light,
        ),
        // 03:10 is 20 minutes after 01:50 here, though 80 on the clock.
        SleepSample(
          source: watch,
          start: DateTime(2026, 3, 29, 3, 10),
          end: DateTime(2026, 3, 29, 7),
          stage: SleepStage.deep,
        ),
      ], day)!;
      expect(night.start, DateTime(2026, 3, 28, 23));
      expect(night.end, DateTime(2026, 3, 29, 7));
      expect(night.asleep, const Duration(hours: 6, minutes: 40));
    });

    test('the autumn night is 25 hours', () {
      final window = nightWindow(DateTime(2026, 10, 25));
      expect(window.start, DateTime(2026, 10, 24, 18));
      expect(window.end.difference(window.start), const Duration(hours: 25));
    });
  }, skip: followsEuDst ? false : 'needs EU daylight saving time');

  group('GetSleepNights', () {
    late FakeHealthSteps fake;

    setUp(() {
      fake = FakeHealthSteps(
        sleepPermissionStatus: HealthPermission.granted,
        sleepList: [
          sample(SleepStage.light, (10, 23, 0), (11, 7, 0)),
          sample(SleepStage.asleep, (12, 18, 30), (12, 19, 30)),
          sample(SleepStage.deep, (12, 23, 0), (13, 6, 0)),
        ],
      );
    });

    test('builds one night per wake day with sleep, oldest first', () async {
      final result = await GetSleepNights(fake)((
        first: DateTime(2026, 5, 11, 8),
        last: DateTime(2026, 5, 13),
      ));
      final nights = result.valueOrNull!;
      expect(
        [for (final n in nights) n.start],
        [DateTime(2026, 5, 10, 23), DateTime(2026, 5, 12, 23)],
      );
    });

    test('a reversed or too long range fails', () async {
      expect(
        (await GetSleepNights(fake)((
          first: DateTime(2026, 5, 12),
          last: DateTime(2026, 5, 11, 23),
        ))).failureOrNull,
        isA<ValidationFailure>(),
      );
      expect(
        (await GetSleepNights(fake)((
          first: DateTime(2027, 6, 1),
          last: DateTime(2028, 6, 1),
        ))).failureOrNull,
        isA<ValidationFailure>(),
      );
    });

    test('a failed read fails', () async {
      fake.sleepPermissionStatus = HealthPermission.denied;
      expect(
        (await GetSleepNights(fake)((
          first: DateTime(2026, 5, 11),
          last: DateTime(2026, 5, 11),
        ))).failureOrNull,
        isA<PermissionFailure>(),
      );
    });
  });
}
