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
/// time. The night's sound segments sit beside it as
/// `night-<yyyyMMdd-HHmmss>-s<NNNN>.m4a` (mono AAC, 16 kHz, numbered from
/// 0001); the ones an `event` keeps are its clips, the rest are deleted by
/// the morning pass, with any segment file of the night that no `sound`
/// line names (one a kill left half written).
///
/// Lines, in the order they are written: `start`; then, while capture runs,
/// `epoch`, `gap`, `sound` and `note` lines interleaved; `stop` once the microphone
/// is off; then the morning pass's `event` lines; `end` last. A night is
/// complete only with its `end` line.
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
///      so 750 samples), of the magnitude of the high-passed acceleration, in
///      g. High-pass per axis: `y[n] = 0.9 · (y[n-1] + x[n] - x[n-1])`, with
///      `y[0] = 0` and the filter state carried across epochs.
///    - `moves`: how many times that magnitude rose above 0.015 g after having
///      been below it for at least 1 s (25 samples). State carries across
///      epochs.
///    - `levelMean`: the epoch's mean sound power in dBFS,
///      `10·log10(mean of each audio buffer's mean square)`; `levelPeak`: the
///      highest single buffer's level in dBFS. Silence floors at -120, which
///      is also both of an epoch without the microphone, written for its
///      movement (iOS).
///    - `"playing":true` only on an epoch in which the app played a sound of
///      its own, however briefly; other epochs have no such field. Its
///      levels hold that sound, and iOS measures them in another input mode,
///      so they do not compare with the other epochs'. Where iOS could not
///      change that mode back, later epochs are measured in it too: the
///      `note` lines tell.
///    - Written to disk every minute (two epochs per append), so a kill loses
///      at most a minute.
/// 3. `gap`, epochs lost to a pause (a phone call, another app taking the
///    audio, the media services resetting), on iOS only those the app was
///    suspended in; written once epochs go on:
///    `{"type":"gap","fromI":120,"toI":131,"reason":"interruption"}` — epochs
///    `fromI` to `toI - 1` are missing.
/// 4. `sound`, a loud stretch cut during the night, written when it closes:
///    `{"type":"sound","at":1229.5,"seconds":6.2,"peak":-31.2,"file":"night-20261205-231204-s0001.m4a"}`
///    - Cut by level alone: a buffer at least 15 dB above the noise floor
///      (the 10th percentile of the `levelMean` of the last 20 epochs not
///      marked `playing`, on iOS of those above -120 in the same input mode,
///      or -60 dBFS until 10 exist) is loud. A segment opens after 0.2 s of
///      loud audio and starts up to 1 s before it; it closes after 2 s
///      without loud audio or at 15 s, and if still loud then, the next one
///      starts at once. At most 2000 a night.
///    - `at`: seconds from `startedAt`, the segment's start including its
///      pre-roll; `seconds`: its length, pre-roll included; `peak`: its
///      loudest buffer in dBFS; `file`: its file beside the log.
/// 5. `note` (iOS), what happened to the audio (the session's modes, routes
///    and interruptions, the engine's stops), for a person looking into the
///    night:
///    `{"type":"note","at":3612.4,"text":"The audio engine stopped"}`
///    - The same is in the device's log, which the phone does not keep for
///      long. Its text is no interface: readers skip it.
/// 6. `stop`, once, when capture stops (asked to, or at the limit), after the
///    microphone is off:
///    `{"type":"stop","i":960,"reason":"stopped","offset":"+03:00","battery":0.61,"charging":true}`
///    - Its fields are the `end` line's, taken at that moment; `end` repeats
///      them once the night's sounds are classified, which can be much later
///      (the classifier runs only while the app is in the foreground).
///      Readers need not read it.
/// 7. `event`, one per `sound` line, written by the morning pass after
///    `stop`, before `end`, in chunks of 25:
///    `{"type":"event","at":1229.5,"seconds":6.2,"kind":"snoring","label":"snoring","confidence":0.83,"peak":-31.2,"clip":"night-20261205-231204-s0001.m4a","model":"apple-sound-v1"}`
///    - `at`, `seconds`, `peak`: its `sound` line's, which it matches by
///      `at`.
///    - `kind`: `snoring`, `cough`, `speech` or `noise`. The classifier's
///      highest confidence per label across the segment's windows is taken;
///      the kept label (`snoring`; `cough`; `speech` or `whispering` for
///      `speech`) with the highest one is the kind if it is at least 0.6,
///      otherwise (or when its file could not be classified) `noise`.
///    - `label`: the classifier's own label, or null for `noise`;
///      `confidence`: 0-1, or null for `noise`.
///    - `clip`: the segment's file name, or null when the file is missing
///      (or the log could not be written as the pass went).
///    - `model`: the id of the model that classified it (`apple-sound-v1`,
///      iOS's built-in one, or the one the app gave), noise included.
///      Logs written before it have none.
/// 8. `end`, once, last:
///    `{"type":"end","i":960,"reason":"stopped","offset":"+03:00","battery":0.61,"charging":true}`
///    - `i`: the number of epoch indexes the session covered (the next index
///      it would have written).
///    - `offset`: the local UTC offset when the line is written (`+HH:MM` or
///      `-HH:MM`), so a night that crosses a daylight saving change dates its
///      wake right. Readers use the start's offset for the bed side and this
///      one for the wake side.
///    - `reason`: `stopped` (asked to stop), `limit` (14 hours reached) or
///      `interrupted` (the app died while capturing).
///    - Written with the `stop` line's values once the events are. A log
///      without `end` is ended by recovery at the next launch: it first cuts
///      the file back to just after its last newline, dropping a line the
///      kill cut short, then writes the missing `event` lines, then appends
///      the `end` line, so a cut line is only ever the last line of a log
///      that has no `end`. With a `stop` line, `end` takes its values;
///      without one, `reason` is `interrupted`, `i` is the larger of one past
///      the last `epoch` line's `i` and the last `gap` line's `toI`,
///      `offset` is the offset at recovery, and battery and charging are
///      null. A log without a whole `start` line is deleted.
///
/// A log without an `end` line is a session still running or classifying
/// its night, or one that died and has not been recovered yet.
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
    this.playing = false,
  });

  final int i;
  final double activity;
  final int moves;
  final double levelMean;
  final double levelPeak;

  /// The app played a sound of its own in it, so its levels do not compare
  /// with the other epochs'.
  final bool playing;

  /// [levelMean] where it is the room's: null while the app played or
  /// without the microphone.
  double? get roomLevel => playing || levelMean <= -120 ? null : levelMean;

  @override
  List<Object?> get props => [
    i,
    activity,
    moves,
    levelMean,
    levelPeak,
    playing,
  ];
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
    this.model,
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

  /// The classifier's id; null in logs written before it was recorded.
  final String? model;

  @override
  List<Object?> get props => [
    at,
    seconds,
    kind,
    label,
    confidence,
    peak,
    clip,
    model,
  ];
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
            playing: json['playing'] == true,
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
            model: json['model'] as String?,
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
