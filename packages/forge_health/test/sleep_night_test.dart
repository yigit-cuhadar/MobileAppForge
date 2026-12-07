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

  test('awake time inside the night is kept, awake over sleep wins', () {
    final night = buildNight([
      sample(SleepStage.awake, (11, 22, 30), (11, 23, 10)),
      sample(SleepStage.light, (11, 23, 0), (12, 3, 0)),
      sample(SleepStage.awake, (12, 3, 0), (12, 3, 30)),
      sample(SleepStage.light, (12, 3, 30), (12, 7, 0)),
      sample(SleepStage.awake, (12, 7, 0), (12, 8, 0)),
    ], wake)!;
    expect(night.start, DateTime(2026, 5, 11, 23, 10));
    expect(night.end, DateTime(2026, 5, 12, 7));
    expect(night.samples.where((s) => s.stage == SleepStage.awake), [
      sample(SleepStage.awake, (12, 3, 0), (12, 3, 30)),
    ]);
    expect(night.asleep, const Duration(hours: 7, minutes: 20));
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

  group('a night belongs to the day it ends', () {
    test('a session crossing 18:00 the day before counts whole', () {
      final night = buildNight([
        sample(SleepStage.asleep, (11, 17, 30), (12, 7, 0), source: phone),
      ], wake)!;
      expect(night.start, DateTime(2026, 5, 11, 17, 30));
      expect(night.asleep, const Duration(hours: 13, minutes: 30));
      expect(buildNight(night.samples, DateTime(2026, 5, 11)), isNull);
    });

    test('stages split at 18:00 stay one run', () {
      final night = buildNight([
        sample(SleepStage.light, (11, 17, 0), (11, 18, 0)),
        sample(SleepStage.deep, (11, 18, 0), (12, 6, 0)),
      ], wake)!;
      expect(night.start, DateTime(2026, 5, 11, 17));
      expect(night.staged, const Duration(hours: 13));
    });

    test('a run ending at 18:00 is that day, just after it the next', () {
      final atSix = sample(SleepStage.asleep, (12, 16, 0), (12, 18, 0));
      expect(buildNight([atSix], wake)!.end, DateTime(2026, 5, 12, 18));
      expect(buildNight([atSix], DateTime(2026, 5, 13)), isNull);

      final after = sample(SleepStage.asleep, (12, 16, 0), (12, 18, 1));
      expect(buildNight([after], wake), isNull);
      expect(
        buildNight([after], DateTime(2026, 5, 13))!.end,
        DateTime(2026, 5, 12, 18, 1),
      );
    });

    test('of the runs ending in the window the longest wins', () {
      final night = buildNight([
        // Ends on the 11th: the day before.
        sample(SleepStage.light, (10, 22, 0), (11, 9, 0)),
        sample(SleepStage.light, (11, 23, 0), (12, 6, 0)),
        sample(SleepStage.light, (12, 14, 0), (12, 15, 0)),
      ], wake)!;
      expect(night.start, DateTime(2026, 5, 11, 23));
    });
  });

  group('overlapping samples of one source', () {
    test('exact duplicates count once', () {
      final light = sample(SleepStage.light, (11, 23, 0), (12, 7, 0));
      final night = buildNight([light, light, light], wake)!;
      expect(night.samples, [light]);
      expect(night.asleep, const Duration(hours: 8));
    });

    test('stages win over unstaged sleep', () {
      final night = buildNight([
        sample(SleepStage.asleep, (11, 23, 0), (12, 7, 0)),
        sample(SleepStage.deep, (12, 1, 0), (12, 2, 0)),
        sample(SleepStage.rem, (12, 5, 0), (12, 7, 0)),
      ], wake)!;
      expect(night.samples, [
        sample(SleepStage.asleep, (11, 23, 0), (12, 1, 0)),
        sample(SleepStage.deep, (12, 1, 0), (12, 2, 0)),
        sample(SleepStage.asleep, (12, 2, 0), (12, 5, 0)),
        sample(SleepStage.rem, (12, 5, 0), (12, 7, 0)),
      ]);
      expect(night.asleep, const Duration(hours: 8));
      expect(night.staged, const Duration(hours: 3));
    });

    test('overlapping stages: awake over deep over REM over light', () {
      final night = buildNight([
        sample(SleepStage.light, (11, 23, 0), (12, 3, 0)),
        sample(SleepStage.rem, (12, 2, 0), (12, 5, 0)),
        sample(SleepStage.deep, (12, 1, 0), (12, 2, 30)),
        sample(SleepStage.awake, (12, 2, 15), (12, 2, 45)),
      ], wake)!;
      expect(night.samples, [
        sample(SleepStage.light, (11, 23, 0), (12, 1, 0)),
        sample(SleepStage.deep, (12, 1, 0), (12, 2, 15)),
        sample(SleepStage.awake, (12, 2, 15), (12, 2, 45)),
        sample(SleepStage.rem, (12, 2, 45), (12, 5, 0)),
      ]);
      expect(
        night.asleep + night.timeIn(SleepStage.awake),
        const Duration(hours: 6),
      );
    });

    test('overlaps do not sway the choice of source', () {
      final staged = [
        for (var i = 0; i < 4; i++)
          sample(SleepStage.light, (11, 23, 0), (12, 2, 0)),
      ];
      final night = buildNight([
        ...staged,
        sample(SleepStage.light, (11, 23, 0), (12, 5, 0), source: phone),
      ], wake)!;
      expect(night.source, phone);
    });
  });

  test('in-bed time comes from every source; alone it is no night', () {
    final inBed = sample(
      SleepStage.inBed,
      (11, 22, 30),
      (12, 7, 30),
      source: phone,
    );
    expect(buildNight([inBed], wake), isNull);
    final night = buildNight([
      inBed,
      sample(SleepStage.inBed, (12, 13, 0), (12, 14, 0), source: phone),
      sample(SleepStage.light, (11, 23, 0), (12, 7, 0)),
    ], wake)!;
    expect(night.source, watch);
    expect(night.inBed, [inBed]);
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

    test('reads a day more on each side', () async {
      fake.sleepList = [
        sample(SleepStage.asleep, (10, 17, 30), (11, 7, 0)),
        sample(SleepStage.asleep, (11, 16, 0), (11, 17, 50)),
        sample(SleepStage.asleep, (11, 18, 10), (11, 20, 0)),
      ];
      final nights = (await GetSleepNights(fake)((
        first: DateTime(2026, 5, 11),
        last: DateTime(2026, 5, 11),
      ))).valueOrNull!;
      // The run from 16:00 goes on past 18:00, so it is the next day's.
      expect(
        [for (final n in nights) n.start],
        [DateTime(2026, 5, 10, 17, 30)],
      );
    });

    test('accepts 366 days', () async {
      expect(
        (await GetSleepNights(fake)((
          first: DateTime(2027, 6, 1),
          last: DateTime(2028, 5, 31),
        ))).valueOrNull,
        isEmpty,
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
