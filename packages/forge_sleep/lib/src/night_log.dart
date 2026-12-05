import 'dart:convert';

import 'package:forge_core/forge_core.dart';

/// One recorded night, read from a night log.
///
/// ## Night log, version 1
///
/// The interface between the night capture and this package. A night log
/// is one UTF-8 JSON Lines file: one JSON object per line, each with a
/// `type`. The writer appends; a reader ignores types it does not know and
/// a last line that does not parse (a write cut off by a kill). Breaking
/// changes bump `version`.
///
/// File name: `night-<yyyyMMdd-HHmmss>.jsonl`, the session's local start
/// time. Clips of that night sit beside it as
/// `night-<yyyyMMdd-HHmmss>-e<NNN>.m4a`.
///
/// Lines, in the order they are written:
///
/// 1. `start`, once, first:
///    `{"type":"start","version":1,"startedAt":"2026-12-05T23:12:04.120+03:00","epochSeconds":30,"platform":"ios","device":"iPhone18,3","battery":0.83,"charging":true}`
///    - `startedAt`: ISO 8601 with milliseconds and the local UTC offset.
///    - `battery`: 0-1, or null when unknown; `charging`: bool, or null.
/// 2. `epoch`, every 30 seconds while running:
///    `{"type":"epoch","i":0,"activity":0.0123,"moves":0,"levelMean":-62.4,"levelPeak":-48.1}`
///    - `i`: index from the start; epoch `i` covers
///      `[startedAt + 30·i s, startedAt + 30·(i+1) s)`. Indexes only grow;
///      missing ones are covered by a `gap` line.
///    - `activity`: the sum, over the epoch's accelerometer samples (25 Hz,
///      so 750 samples), of the magnitude of the high-passed acceleration,
///      in g. High-pass per axis: `y[n] = 0.9 · (y[n-1] + x[n] - x[n-1])`,
///      with `y[0] = 0` and the filter state carried across epochs.
///    - `moves`: how many times that magnitude rose above 0.015 g after
///      having been below it for at least 1 s (25 samples). State carries
///      across epochs.
///    - `levelMean`: the epoch's mean sound power in dBFS,
///      `10·log10(mean of each audio buffer's mean square)`; `levelPeak`:
///      the highest single buffer's level in dBFS. Silence floors at -120.
///    - Written to disk every minute (two epochs per append), so a kill
///      loses at most a minute.
/// 3. `gap`, when capture was paused (a phone call, another app taking the
///    audio, the media services resetting), written when it resumes:
///    `{"type":"gap","fromI":120,"toI":131,"reason":"interruption"}`:
///    epochs `fromI` to `toI - 1` are missing.
/// 4. `event`, a sound event, written when it ends:
///    `{"type":"event","at":1234.5,"seconds":11.0,"kind":"snoring","label":"snoring","confidence":0.83,"peak":-31.2,"clip":"night-20261205-231204-e003.m4a"}`
///    - `at`: seconds from `startedAt`; `seconds`: length.
///    - `kind`: `snoring`, `cough`, `speech` or `noise`; `label`: the
///      classifier's own label, or null for `noise`; `confidence`: 0-1, or
///      null for `noise`; `peak`: dBFS; `clip`: the clip's file name beside
///      the log, or null.
/// 5. `end`, once, last:
///    `{"type":"end","i":960,"reason":"stopped","offset":"+03:00","battery":0.61,"charging":true}`
///    - `i`: the number of epoch indexes the session covered (the next
///      index it would have written).
///    - `offset`: the local UTC offset when the line is written (`+HH:MM`
///      or `-HH:MM`), so a night that crosses a daylight saving change
///      dates its wake right. Readers use the start's offset for the bed
///      side and this one for the wake side.
///    - `reason`: `stopped` (asked to stop), `limit` (14 hours reached) or
///      `interrupted` (written by recovery at the next launch: the app
///      died; there `i` is one past the last epoch line, `offset` is the
///      offset at recovery, and battery and charging are null). Recovery
///      first cuts the file back to just after its last newline, dropping
///      a line the kill cut short, then appends the `end` line, so a cut
///      line is only ever the last line of a log that has no `end`.
///
/// A log without an `end` line is a session still running or one that
/// died and has not been recovered yet.
class NightLog extends Equatable {
  const NightLog({
    required this.startedAt,
    required this.offset,
    required this.platform,
    required this.device,
    required this.battery,
    required this.charging,
    required this.epochs,
    required this.gaps,
    required this.events,
    required this.end,
  });

  /// The only version this package reads.
  static const version = 1;

  /// The only epoch length version 1 has.
  static const epochSeconds = 30;

  /// Reads a log; ignores a last line that is not JSON (cut by a kill) and
  /// throws [FormatException] for any other malformed line, a missing or
  /// second `start`, or another version.
  factory NightLog.parse(String text) {
    final lines = const LineSplitter()
        .convert(text)
        .where((l) => l.trim().isNotEmpty)
        .toList();
    final builder = _Builder();
    for (var n = 0; n < lines.length; n++) {
      final Object? json;
      try {
        json = jsonDecode(lines[n]);
      } on FormatException {
        if (n == lines.length - 1) break;
        rethrow;
      }
      try {
        builder.add(json);
      } on FormatException {
        rethrow;
      } on Object catch (e) {
        throw FormatException('Line ${n + 1}: $e', lines[n]);
      }
    }
    return builder.build();
  }

  /// When the session started, in UTC.
  final DateTime startedAt;

  /// The local UTC offset at the start, for the bed side.
  final Duration offset;
  final String platform;
  final String device;

  /// Battery level 0-1 at the start, or null when unknown.
  final double? battery;
  final bool? charging;
  final List<NightEpoch> epochs;
  final List<NightGap> gaps;
  final List<SoundEvent> events;

  /// Null while the session runs or until a died one is recovered.
  final NightEnd? end;

  /// The local UTC offset for the wake side: the end's, or the start's
  /// while there is no end.
  Duration get wakeOffset => end?.offset ?? offset;

  /// The session did not end cleanly or lost epochs.
  bool get interrupted =>
      end == null ||
      end!.reason == NightEndReason.interrupted ||
      gaps.isNotEmpty;

  @override
  List<Object?> get props => [
    startedAt,
    offset,
    platform,
    device,
    battery,
    charging,
    epochs,
    gaps,
    events,
    end,
  ];
}

class NightEpoch extends Equatable {
  const NightEpoch({
    required this.i,
    required this.activity,
    required this.moves,
    required this.levelMean,
    required this.levelPeak,
  });

  final int i;
  final double activity;
  final int moves;
  final double levelMean;
  final double levelPeak;

  @override
  List<Object?> get props => [i, activity, moves, levelMean, levelPeak];
}

/// Epochs [fromI] to [toI] - 1 are missing.
class NightGap extends Equatable {
  const NightGap({
    required this.fromI,
    required this.toI,
    required this.reason,
  });

  final int fromI;
  final int toI;
  final String reason;

  @override
  List<Object?> get props => [fromI, toI, reason];
}

class SoundEvent extends Equatable {
  const SoundEvent({
    required this.at,
    required this.seconds,
    required this.kind,
    required this.label,
    required this.confidence,
    required this.peak,
    required this.clip,
  });

  /// Seconds from the session's start.
  final double at;
  final double seconds;

  /// `snoring`, `cough`, `speech` or `noise`.
  final String kind;
  final String? label;
  final double? confidence;
  final double peak;
  final String? clip;

  @override
  List<Object?> get props => [at, seconds, kind, label, confidence, peak, clip];
}

enum NightEndReason { stopped, limit, interrupted }

class NightEnd extends Equatable {
  const NightEnd({
    required this.i,
    required this.reason,
    required this.offset,
    required this.battery,
    required this.charging,
  });

  /// The number of epoch indexes the session covered.
  final int i;
  final NightEndReason reason;

  /// The local UTC offset when the line was written.
  final Duration offset;
  final double? battery;
  final bool? charging;

  @override
  List<Object?> get props => [i, reason, offset, battery, charging];
}

class _Builder {
  DateTime? startedAt;
  Duration? offset;
  String? platform;
  String? device;
  double? battery;
  bool? charging;
  final epochs = <NightEpoch>[];
  final gaps = <NightGap>[];
  final events = <SoundEvent>[];
  NightEnd? end;

  void add(Object? line) {
    final json = line as Map<String, Object?>;
    final type = json['type'] as String;
    if (type != 'start' && startedAt == null) {
      throw const FormatException('The log does not open with a start line');
    }
    switch (type) {
      case 'start':
        if (startedAt != null) {
          throw const FormatException('A second start line');
        }
        if (json['version'] != NightLog.version) {
          throw FormatException('Unknown version ${json['version']}');
        }
        if (json['epochSeconds'] != NightLog.epochSeconds) {
          throw FormatException('Epochs of ${json['epochSeconds']} s');
        }
        final (utc, off) = _parseStart(json['startedAt'] as String);
        platform = json['platform'] as String;
        device = json['device'] as String;
        battery = (json['battery'] as num?)?.toDouble();
        charging = json['charging'] as bool?;
        offset = off;
        startedAt = utc;
      case 'epoch':
        final i = json['i'] as int;
        if (epochs.isNotEmpty && i <= epochs.last.i) {
          throw FormatException('Epoch $i after ${epochs.last.i}');
        }
        epochs.add(
          NightEpoch(
            i: i,
            activity: (json['activity'] as num).toDouble(),
            moves: json['moves'] as int,
            levelMean: (json['levelMean'] as num).toDouble(),
            levelPeak: (json['levelPeak'] as num).toDouble(),
          ),
        );
      case 'gap':
        gaps.add(
          NightGap(
            fromI: json['fromI'] as int,
            toI: json['toI'] as int,
            reason: json['reason'] as String,
          ),
        );
      case 'event':
        events.add(
          SoundEvent(
            at: (json['at'] as num).toDouble(),
            seconds: (json['seconds'] as num).toDouble(),
            kind: json['kind'] as String,
            label: json['label'] as String?,
            confidence: (json['confidence'] as num?)?.toDouble(),
            peak: (json['peak'] as num).toDouble(),
            clip: json['clip'] as String?,
          ),
        );
      case 'end':
        end = NightEnd(
          i: json['i'] as int,
          reason: NightEndReason.values.byName(json['reason'] as String),
          // Logs written before the end carried an offset have none.
          offset: json['offset'] == null
              ? offset!
              : _parseOffset(json['offset'] as String),
          battery: (json['battery'] as num?)?.toDouble(),
          charging: json['charging'] as bool?,
        );
    }
  }

  NightLog build() {
    if (startedAt == null) throw const FormatException('No start line');
    return NightLog(
      startedAt: startedAt!,
      offset: offset!,
      platform: platform!,
      device: device!,
      battery: battery,
      charging: charging,
      epochs: List.unmodifiable(epochs),
      gaps: List.unmodifiable(gaps),
      events: List.unmodifiable(events),
      end: end,
    );
  }
}

final _offsetPattern = RegExp(r'(Z|[+-]\d{2}:?\d{2})$');

/// The instant in UTC and the offset the timestamp was written with, which
/// [DateTime.parse] drops.
(DateTime, Duration) _parseStart(String text) {
  final match = _offsetPattern.firstMatch(text);
  if (match == null) {
    throw FormatException('startedAt has no UTC offset', text);
  }
  return (DateTime.parse(text).toUtc(), _parseOffset(match[1]!));
}

/// `Z`, `+HH:MM` or `-HH:MM` (the colon optional).
Duration _parseOffset(String text) {
  if (text == 'Z') return Duration.zero;
  final match = RegExp(r'^([+-])(\d{2}):?(\d{2})$').firstMatch(text);
  if (match == null) throw FormatException('Not a UTC offset', text);
  final offset = Duration(
    hours: int.parse(match[2]!),
    minutes: int.parse(match[3]!),
  );
  return match[1] == '-' ? -offset : offset;
}
