import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Why the session or [NightCapture.listen] could not start (or the
/// classifier could not load). [unsupported]: listening off iOS.
enum NightCaptureError {
  alreadyRunning,
  microphoneDenied,
  audioUnavailable,
  unsupported,
}

final class NightCaptureException implements Exception {
  const NightCaptureException(this.code, [this.message]);

  final NightCaptureError code;
  final String? message;

  @override
  String toString() => 'NightCaptureException(${code.name}): $message';
}

/// The running session, or the last one of this process
/// ([running] false); without any, only [running] is set.
final class CaptureStatus {
  const CaptureStatus({
    required this.running,
    this.finishing = false,
    this.logPath,
    this.startedAt,
    this.epochs = 0,
    this.lastWrite,
    this.sounds = 0,
    this.paused = false,
  });

  final bool running;

  /// A night's sounds are being classified, or wait for the app to be
  /// active to be: this session's after it stopped, or a log [recover]
  /// ends. No new session starts meanwhile.
  final bool finishing;
  final String? logPath;
  final DateTime? startedAt;

  /// Epoch lines written to the log.
  final int epochs;
  final DateTime? lastWrite;

  /// Loud stretches cut so far (`sound` lines).
  final int sounds;

  /// In an interruption (a call, another app's audio).
  final bool paused;
}

/// A sound the classifier recognises, as night logs name them.
enum SoundKind { snoring, cough, speech }

/// A moment of [NightCapture.listen].
final class Listening {
  const Listening({required this.level, this.kind});

  /// The mean level in dBFS since the last moment, as night logs measure
  /// `levelMean`.
  final double level;

  /// What the classifier last recognised with a confidence of at least
  /// 0.6; null for anything else, silence included.
  final SoundKind? kind;
}

/// The one overnight session of the process, on iOS.
class NightCapture {
  const NightCapture();

  static const _channel = MethodChannel('forge_night_capture');
  static const _listening = EventChannel('forge_night_capture/listen');

  Future<bool> microphoneGranted() => _invoke<bool>('microphoneGranted');

  /// Asks for the microphone if it was never asked; whether it is granted.
  Future<bool> requestMicrophone() => _invoke<bool>('requestMicrophone');

  /// Starts a session writing into [folder], created if missing; the log's
  /// path. Throws [NightCaptureException].
  Future<String> start({required String folder}) =>
      _invoke<String>('start', {'folder': folder});

  /// Ends the session, if one runs. Completes once the night is complete:
  /// its sounds classified (which can take minutes after a loud night, and
  /// waits while the app is in the background) and its `end` line
  /// written. Called again meanwhile, it completes then too.
  Future<void> stop() async {
    await _invoke<void>('stop');
  }

  /// While the app plays a sound of its own, such as an alarm: the
  /// session keeps measuring movement and sound level, but cuts no loud
  /// stretch, and the one being cut ends at once. Unmuted, cutting goes
  /// on from that moment. Without a running session, nothing.
  Future<void> setSoundsMuted(bool muted) async {
    await _invoke<void>('setSoundsMuted', {'muted': muted});
  }

  Future<CaptureStatus> status() async {
    final map = await _invoke<Map<Object?, Object?>>('status');
    DateTime? time(Object? ms) =>
        ms is int ? DateTime.fromMillisecondsSinceEpoch(ms) : null;
    return CaptureStatus(
      running: map['running'] == true,
      finishing: map['finishing'] == true,
      logPath: map['logPath'] as String?,
      startedAt: time(map['startedAt']),
      epochs: map['epochs'] as int? ?? 0,
      lastWrite: time(map['lastWrite']),
      sounds: map['sounds'] as int? ?? 0,
      paused: map['paused'] == true,
    );
  }

  /// While the app is in the foreground, about four times a second, the
  /// sound level and the kind heard, until the subscription is cancelled.
  /// It runs its own play-and-record audio session, in which haptics and
  /// system sounds still play, and sets back the session it found when
  /// cancelled. In the background it pauses; it goes on when the app is
  /// active again.
  ///
  /// The stream ends with a [NightCaptureException]: `unsupported` off
  /// iOS, `alreadyRunning` while a night records or is classified (and
  /// [start] is refused while it listens), `microphoneDenied`, or
  /// `audioUnavailable` when it cannot listen. One listening at a time:
  /// await the subscription's cancel before listening again.
  Stream<Listening> listen() {
    if (defaultTargetPlatform != TargetPlatform.iOS) {
      return Stream.error(
        const NightCaptureException(
          NightCaptureError.unsupported,
          'Listening runs on iOS only',
        ),
      );
    }
    return _listening
        .receiveBroadcastStream()
        .map((event) {
          final map = event as Map<Object?, Object?>;
          return Listening(
            level: (map['level'] as num).toDouble(),
            kind: SoundKind.values
                .where((kind) => kind.name == map['kind'])
                .firstOrNull,
          );
        })
        .handleError(
          (Object error) => throw _mapped(error as PlatformException),
          test: (error) => error is PlatformException,
        );
  }

  /// The built-in sound classifier's labels.
  Future<List<String>> soundLabels() async =>
      (await _invoke<List<Object?>>('soundLabels')).cast<String>();

  /// Ends every log in [folder] that has no `end` line, except the
  /// session's that runs or finishes; one without a whole `start` line is
  /// deleted. A log is cut back to just after its last newline (dropping a
  /// line a kill cut short), its sounds are classified (a failure leaves
  /// them unclassified), then it gets its end line: from its `stop` line
  /// when capture had stopped, else an `interrupted` one with the device's
  /// current UTC offset, past its last epoch and its last gap. The
  /// recovered logs' paths.
  Future<List<String>> recover(String folder) async {
    final directory = Directory(folder);
    if (!await directory.exists()) return [];
    final current = await status();
    final running = current.running || current.finishing
        ? current.logPath
        : null;
    final recovered = <String>[];
    final logs = await directory
        .list()
        .where((entry) => entry is File && entry.path.endsWith('.jsonl'))
        .cast<File>()
        .toList();
    logs.sort((a, b) => a.path.compareTo(b.path));
    for (final log in logs) {
      if (log.path == running) continue;
      final bytes = await log.readAsBytes();
      if (!_startsRight(bytes)) {
        // Killed before its start line was whole: nothing to keep.
        await log.delete();
        continue;
      }
      final kept = bytes.lastIndexOf(0x0A) + 1;
      var ended = false;
      var next = 0;
      Map<Object?, Object?>? stop;
      for (final line in const LineSplitter().convert(
        utf8.decode(bytes.sublist(0, kept), allowMalformed: true),
      )) {
        final Object? json;
        try {
          json = jsonDecode(line);
        } on FormatException {
          continue;
        }
        if (json is! Map) continue;
        if (json['type'] == 'end') ended = true;
        if (json['type'] == 'stop') stop = json;
        if (json['type'] == 'epoch' && json['i'] is int) {
          next = max(next, (json['i'] as int) + 1);
        }
        if (json['type'] == 'gap' && json['toI'] is int) {
          next = max(next, json['toI'] as int);
        }
      }
      if (ended) continue;
      // Cut first: the morning pass appends event lines after it.
      final cut = await log.open(mode: FileMode.writeOnlyAppend);
      try {
        await cut.truncate(kept);
      } finally {
        await cut.close();
      }
      try {
        await _invoke<void>('classify', {'logPath': log.path});
      } on Exception {
        // Unclassified sounds stay without events; the night still ends.
      }
      final end = jsonEncode({
        'type': 'end',
        'i': stop?['i'] ?? next,
        'reason': stop?['reason'] ?? 'interrupted',
        'offset': stop?['offset'] ?? _utcOffset(DateTime.now().timeZoneOffset),
        'battery': stop?['battery'],
        'charging': stop?['charging'],
      });
      final file = await log.open(mode: FileMode.writeOnlyAppend);
      try {
        await file.setPosition(await file.length());
        await file.writeString('$end\n');
        await file.flush();
      } finally {
        await file.close();
      }
      recovered.add(log.path);
    }
    return recovered;
  }

  static bool _startsRight(List<int> bytes) {
    final newline = bytes.indexOf(0x0A);
    if (newline < 0) return false;
    try {
      final json = jsonDecode(utf8.decode(bytes.sublist(0, newline)));
      return json is Map && json['type'] == 'start';
    } on FormatException {
      return false;
    }
  }

  /// `+HH:MM` or `-HH:MM`, as night logs write offsets.
  static String _utcOffset(Duration offset) {
    final minutes = offset.inMinutes.abs();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${offset.isNegative ? '-' : '+'}'
        '${two(minutes ~/ 60)}:${two(minutes % 60)}';
  }

  Future<T> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return (await _channel.invokeMethod<T>(method, arguments)) as T;
    } on PlatformException catch (error) {
      throw _mapped(error);
    }
  }

  /// A [NightCaptureException] when [error] carries one of its codes.
  static Exception _mapped(PlatformException error) {
    final code = NightCaptureError.values
        .where((code) => code.name == error.code)
        .firstOrNull;
    return code == null ? error : NightCaptureException(code, error.message);
  }
}
