import 'sleep_models.dart';

/// Sleep pieces of one source closer than this are one run.
const sleepJoinGap = Duration(hours: 1);

/// Where one source's samples overlap, the first of these wins: awake over
/// any sleep, a stage over unstaged sleep, and among stages deep over REM
/// over light.
const sleepStagePriority = [
  SleepStage.awake,
  SleepStage.deep,
  SleepStage.rem,
  SleepStage.light,
  SleepStage.asleep,
];

/// The night of the local wake day of [day] is the run of sleep that ends in
/// `(start, end]`: after 18:00 the day before, up to 18:00 that day, so a
/// nap ending after 18:00 belongs to the next day. Built by calendar day: a
/// window across a daylight saving change is 23 or 25 hours.
({DateTime start, DateTime end}) nightWindow(DateTime day) {
  final local = day.toLocal();
  return (
    start: DateTime(local.year, local.month, local.day - 1, 18),
    end: DateTime(local.year, local.month, local.day, 18),
  );
}

/// The night ending on the wake day of [day], or null when no run of sleep
/// ends in its [nightWindow].
///
/// Each source's samples are first made one timeline without overlaps, by
/// [sleepStagePriority]; exact duplicates collapse. Its runs join sleep less
/// than [sleepJoinGap] apart, and its night is the longest run ending in the
/// window. Of several sources, the one with the most staged time is taken
/// whole, then the most sleep; sources are never added together.
///
/// In-bed samples are never sleep, so in-bed alone makes no night. The
/// night's [SleepNight.inBed] holds those of every source that overlap it:
/// an iPhone records in-bed time while the watch records the stages.
///
/// Pass every sample that may belong to a run ending in the window, e.g.
/// those starting from 18:00 two days before [day]: a run that began before
/// the window counts whole, and one cut short at the end of the samples
/// may be filed a day early.
SleepNight? buildNight(Iterable<SleepSample> samples, DateTime day) {
  final window = nightWindow(day);
  final bySource = <String, List<SleepSample>>{};
  final inBed = <SleepSample>[];
  for (final s in samples) {
    if (s.stage == SleepStage.inBed) {
      inBed.add(s);
    } else {
      (bySource[s.source.id] ??= []).add(s);
    }
  }
  final ids = bySource.keys.toList()..sort();
  SleepNight? best;
  for (final id in ids) {
    final night = _night(_timeline(bySource[id]!), window);
    if (night == null) continue;
    if (best == null ||
        night.staged > best.staged ||
        (night.staged == best.staged && night.asleep > best.asleep)) {
      best = night;
    }
  }
  if (best == null) return null;
  return SleepNight(
    source: best.source,
    start: best.start,
    end: best.end,
    samples: best.samples,
    inBed: [
      for (final s in inBed)
        if (s.start.isBefore(best.end) && s.end.isAfter(best.start)) s,
    ]..sort((a, b) => a.start.compareTo(b.start)),
  );
}

/// One source's samples as a timeline without overlaps, oldest first, equal
/// neighbours merged.
List<SleepSample> _timeline(List<SleepSample> samples) {
  final source = samples.first.source;
  final events = <(int, int, SleepStage)>[
    for (final s in samples)
      if (s.end.isAfter(s.start)) ...[
        (s.start.microsecondsSinceEpoch, 1, s.stage),
        (s.end.microsecondsSinceEpoch, -1, s.stage),
      ],
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  final open = {for (final stage in sleepStagePriority) stage: 0};
  final timeline = <SleepSample>[];
  int? previous;
  for (var i = 0; i < events.length;) {
    final time = events[i].$1;
    if (previous != null && time > previous) {
      final stage = sleepStagePriority.where((s) => open[s]! > 0).firstOrNull;
      if (stage != null) {
        final start = DateTime.fromMicrosecondsSinceEpoch(previous);
        final end = DateTime.fromMicrosecondsSinceEpoch(time);
        final last = timeline.lastOrNull;
        if (last != null && last.stage == stage && last.end == start) {
          timeline.last = SleepSample(
            source: source,
            start: last.start,
            end: end,
            stage: stage,
          );
        } else {
          timeline.add(
            SleepSample(source: source, start: start, end: end, stage: stage),
          );
        }
      }
    }
    for (; i < events.length && events[i].$1 == time; i++) {
      open[events[i].$3] = open[events[i].$3]! + events[i].$2;
    }
    previous = time;
  }
  return timeline;
}

/// The longest run of [timeline]'s sleep that ends in [window], the
/// earliest of equal ones, with the timeline cut to it.
SleepNight? _night(
  List<SleepSample> timeline,
  ({DateTime start, DateTime end}) window,
) {
  final runs = <({DateTime start, DateTime end})>[];
  for (final s in timeline.where((s) => s.stage.isSleep)) {
    final last = runs.lastOrNull;
    if (last != null && s.start.difference(last.end) < sleepJoinGap) {
      runs.last = (start: last.start, end: s.end);
    } else {
      runs.add((start: s.start, end: s.end));
    }
  }
  ({DateTime start, DateTime end})? longest;
  for (final run in runs) {
    if (!run.end.isAfter(window.start) || run.end.isAfter(window.end)) {
      continue;
    }
    if (longest == null ||
        run.end.difference(run.start) > longest.end.difference(longest.start)) {
      longest = run;
    }
  }
  if (longest == null) return null;
  final run = longest;
  return SleepNight(
    source: timeline.first.source,
    start: run.start,
    end: run.end,
    samples: [
      for (final s in timeline)
        if (s.start.isBefore(run.end) && s.end.isAfter(run.start))
          SleepSample(
            source: s.source,
            start: s.start.isBefore(run.start) ? run.start : s.start,
            end: s.end.isAfter(run.end) ? run.end : s.end,
            stage: s.stage,
          ),
    ],
    inBed: const [],
  );
}
