import 'dart:math';

/// The engine's fades an app may show or wait for.
abstract final class SoundscapeTiming {
  /// How long the sleep timer's fade lasts before playback stops.
  static const timerFade = Duration(seconds: 30);

  /// A stop that is not the timer's, unless it asks for a longer one.
  static const stopFade = Duration(seconds: 1);
}

/// A fade to silence is a quadratic curve in this many linear steps.
const fadeSteps = 6;

/// A take crossfade is an equal-power curve in this many linear steps.
const crossfadeSteps = 4;

/// A layer added to or removed from a playing mix.
const layerFade = Duration(seconds: 2);

/// A layer's volume moving to a new value, short enough to follow a slider
/// without a zipper noise.
const volumeGlide = Duration(milliseconds: 150);

/// The longest crossfade between two takes; shorter takes crossfade over a
/// quarter of the shortest one.
const maxCrossfade = Duration(seconds: 5);

/// A one-shot's volume, relative to its layer's.
const shotVolume = (min: 0.5, max: 1.0);

/// A one-shot's pan lies within ± this (-1 is left, 1 right).
const shotPan = 0.7;

/// One take's turn in a loop layer: it starts at [startAt] into the take
/// and sounds alone for [hold] between its fade-in and its fade-out.
typedef TakeTurn = ({int take, Duration startAt, Duration hold});

/// Picks the takes of a loop layer. Every turn starts at a random point of a
/// take other than the last, and the take's audible time, fades included,
/// stays under its length, so no stretch of it is heard twice in a row.
class LoopPlanner {
  LoopPlanner(this.lengths, this._random) : crossfade = _crossfade(lengths) {
    if (lengths.isEmpty || lengths.any((l) => l <= Duration.zero)) {
      throw ArgumentError.value(lengths, 'lengths');
    }
  }

  /// The length of each take.
  final List<Duration> lengths;
  final Random _random;

  /// How long two takes overlap.
  final Duration crossfade;

  int? _last;

  static Duration _crossfade(List<Duration> lengths) {
    if (lengths.isEmpty) return Duration.zero;
    final quarter = lengths.reduce((a, b) => a < b ? a : b) ~/ 4;
    return quarter < maxCrossfade ? quarter : maxCrossfade;
  }

  TakeTurn next() {
    final take = _pickOther(_random, lengths.length, _last);
    _last = take;
    final length = lengths[take];
    return (
      take: take,
      startAt: _between(_random, Duration.zero, length),
      hold: _between(_random, length ~/ 4, length - crossfade * 2),
    );
  }
}

/// One one-shot of a scatter layer: [shot] starts [delay] after the last
/// one started (or after the layer started), at [volume] relative to the
/// layer and at [pan].
typedef ShotTurn = ({int shot, Duration delay, double volume, double pan});

/// Picks the one-shots of a scatter layer. The first comes within
/// `minGap * scale` of the start, so an added layer is soon heard; the
/// rest are `minGap * scale` to `maxGap * scale` apart, start to start.
class ScatterPlanner {
  ScatterPlanner(this.count, this.minGap, this.maxGap, this._random) {
    if (count < 1) throw ArgumentError.value(count, 'count');
    checkGaps(minGap, maxGap);
  }

  final int count;
  final Duration minGap;
  final Duration maxGap;
  final Random _random;

  /// The layer's gap scale, above zero.
  var scale = 1.0;

  int? _last;

  ShotTurn next() {
    final first = _last == null;
    final shot = _pickOther(_random, count, _last);
    _last = shot;
    const volume = shotVolume;
    const pan = shotPan;
    return (
      shot: shot,
      delay: first
          ? _between(_random, Duration.zero, minGap * scale)
          : _between(_random, minGap * scale, maxGap * scale),
      volume: volume.min + _random.nextDouble() * (volume.max - volume.min),
      pan: (_random.nextDouble() * 2 - 1) * pan,
    );
  }

  /// Changes [scale] to [to] while a shot waits [left] more, and returns
  /// its new wait: [left] times `to / scale`, but never ending within
  /// `minGap * to` of the last shot, which started [sinceLast] ago (null
  /// before the first). The waiting shot stays the same, so a change is
  /// heard within the scaled wait and never plays a shot of its own; a
  /// drag through many values waits as long as one move to the last.
  Duration rescale(double to, Duration left, Duration? sinceLast) {
    final scaled = left * (to / scale);
    scale = to;
    if (sinceLast == null) return scaled;
    final floor = minGap * to - sinceLast;
    return scaled > floor ? scaled : floor;
  }
}

/// One step of a fade: the gain ramps linearly to [gain] over [length].
typedef FadeStep = ({Duration length, double gain});

/// A fade from [from] to silence over [over], following
/// `from * (1 - t)²`, as [fadeSteps] linear steps: the loudness falls
/// evenly to the ear rather than holding and then dropping.
List<FadeStep> fadeOut(double from, Duration over) {
  const n = fadeSteps;
  return [
    for (var k = 1; k <= n; k++)
      (length: over ~/ n, gain: from * pow(1 - k / n, 2).toDouble()),
  ];
}

/// One step of a crossfade: the incoming take ramps linearly to [fadeIn]
/// and the outgoing one to [fadeOut] over [length].
typedef CrossfadeStep = ({Duration length, double fadeIn, double fadeOut});

/// An equal-power crossfade over [over], `sin` in and `cos` out, as
/// [crossfadeSteps] linear steps: the sum's loudness holds steady where a
/// linear crossfade dips in the middle.
List<CrossfadeStep> crossfade(Duration over) {
  const n = crossfadeSteps;
  return [
    for (var k = 1; k <= n; k++)
      (
        length: over ~/ n,
        fadeIn: k == n ? 1.0 : sin(k / n * pi / 2),
        fadeOut: k == n ? 0.0 : cos(k / n * pi / 2),
      ),
  ];
}

/// Throws unless the gaps are a positive range.
void checkGaps(Duration minGap, Duration maxGap) {
  if (minGap.isNegative || maxGap <= Duration.zero || maxGap < minGap) {
    throw ArgumentError('Gap $minGap to $maxGap');
  }
}

int _pickOther(Random random, int count, int? last) {
  if (count == 1) return 0;
  if (last == null) return random.nextInt(count);
  final pick = random.nextInt(count - 1);
  return pick >= last ? pick + 1 : pick;
}

Duration _between(Random random, Duration min, Duration max) =>
    min + (max - min) * random.nextDouble();
