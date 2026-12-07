import 'sleep_models.dart';

/// Sleep pieces of one source closer than this are one run.
const sleepJoinGap = Duration(hours: 1);

/// The samples of the night ending on the local wake day of [day] are those
/// that start in `[start, end)`: 18:00 the day before to 18:00 that day,
/// local time, so a nap after 18:00 belongs to the next day. Built by
/// calendar day: a window across a daylight saving change is 23 or 25 hours.
({DateTime start, DateTime end}) nightWindow(DateTime day) {
  final local = day.toLocal();
  return (
    start: DateTime(local.year, local.month, local.day - 1, 18),
    end: DateTime(local.year, local.month, local.day, 18),
  );
}

/// The night ending on the wake day of [day], or null without sleep in its
/// [nightWindow]. Per source, the night is its longest run of sleep, pieces
/// less than [sleepJoinGap] apart joined. When several sources have one, the
/// one with the most staged time is taken whole, then the most sleep; sources
/// are never added together. Samples outside the window are ignored.
SleepNight? buildNight(Iterable<SleepSample> samples, DateTime day) {
  final window = nightWindow(day);
  final bySource = <String, List<SleepSample>>{};
  for (final s in samples) {
    if (s.start.isBefore(window.start) || !s.start.isBefore(window.end)) {
      continue;
    }
    (bySource[s.source.id] ??= []).add(s);
  }
  final ids = bySource.keys.toList()..sort();
  SleepNight? best;
  for (final id in ids) {
    final night = _longestRun(bySource[id]!);
    if (night == null) continue;
    if (best == null ||
        night.staged > best.staged ||
        (night.staged == best.staged && night.asleep > best.asleep)) {
      best = night;
    }
  }
  return best;
}

/// The longest run of one source's sleep, the earliest of equal ones.
SleepNight? _longestRun(List<SleepSample> samples) {
  final sleep = samples.where((s) => s.stage.isSleep).toList()
    ..sort((a, b) => a.start.compareTo(b.start));
  if (sleep.isEmpty) return null;

  ({DateTime start, DateTime end})? longest;
  var start = sleep.first.start;
  var end = sleep.first.end;
  void close() {
    if (longest == null ||
        end.difference(start) > longest!.end.difference(longest!.start)) {
      longest = (start: start, end: end);
    }
  }

  for (final s in sleep.skip(1)) {
    if (s.start.difference(end) < sleepJoinGap) {
      if (s.end.isAfter(end)) end = s.end;
    } else {
      close();
      start = s.start;
      end = s.end;
    }
  }
  close();

  final run = longest!;
  bool overlaps(SleepSample s) =>
      s.start.isBefore(run.end) && s.end.isAfter(run.start);
  final inRun = <SleepSample>[
    for (final s in sleep)
      if (!s.start.isBefore(run.start) && s.start.isBefore(run.end)) s,
    for (final s in samples)
      if (s.stage == SleepStage.awake && overlaps(s))
        SleepSample(
          source: s.source,
          start: s.start.isBefore(run.start) ? run.start : s.start,
          end: s.end.isAfter(run.end) ? run.end : s.end,
          stage: s.stage,
        ),
  ]..sort((a, b) => a.start.compareTo(b.start));
  return SleepNight(
    source: sleep.first.source,
    start: run.start,
    end: run.end,
    samples: inRun,
    inBed: [
      for (final s in samples)
        if (s.stage == SleepStage.inBed && overlaps(s)) s,
    ]..sort((a, b) => a.start.compareTo(b.start)),
  );
}
