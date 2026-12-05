import 'dart:convert';

/// A night log of per-minute activities, each split evenly over the
/// minute's two epochs; a null minute is missing (covered by a gap line).
/// A minute at 10 or more gets [restlessMoves] moves unless [moves] names
/// it.
String nightText(
  List<double?> minutes, {
  Map<int, int> moves = const {},
  int restlessMoves = 2,
  String startedAt = '2026-12-05T23:00:00.000+03:00',
  bool end = true,
  String endOffset = '+03:00',
  int? epochCount,
}) {
  final count = epochCount ?? minutes.length * 2;
  final lines = <Map<String, Object?>>[
    {
      'type': 'start',
      'version': 1,
      'startedAt': startedAt,
      'epochSeconds': 30,
      'platform': 'ios',
      'device': 'test',
      'battery': null,
      'charging': null,
    },
  ];
  int? gapFrom;
  for (var m = 0; m < minutes.length; m++) {
    final a = minutes[m];
    if (a == null) {
      gapFrom ??= 2 * m;
      continue;
    }
    if (gapFrom != null) {
      lines.add({
        'type': 'gap',
        'fromI': gapFrom,
        'toI': 2 * m,
        'reason': 'interruption',
      });
      gapFrom = null;
    }
    final mv = moves[m] ?? (a >= 10 ? restlessMoves : 0);
    for (var k = 0; k < 2; k++) {
      if (2 * m + k >= count) break;
      lines.add({
        'type': 'epoch',
        'i': 2 * m + k,
        'activity': a / 2,
        'moves': k == 0 ? mv : 0,
        'levelMean': -60.0,
        'levelPeak': -50.0,
      });
    }
  }
  if (end) {
    lines.add({
      'type': 'end',
      'i': count,
      'reason': 'stopped',
      'offset': endOffset,
      'battery': null,
      'charging': null,
    });
  }
  return lines.map(jsonEncode).join('\n');
}

/// [count] minutes at 1.0 with [blocks] of (first, last, activity) laid
/// over them in order.
List<double?> minutes(
  int count, [
  List<(int, int, double?)> blocks = const [],
]) {
  final list = List<double?>.filled(count, 1.0);
  for (final (first, last, value) in blocks) {
    for (var m = first; m <= last; m++) {
      list[m] = value;
    }
  }
  return list;
}

/// 240 minutes: restless 0-14 (wake 0-15), then quiet; onset at 16.
List<double?> base([List<(int, int, double?)> blocks = const []]) =>
    minutes(240, [(0, 14, 20.0), ...blocks]);
