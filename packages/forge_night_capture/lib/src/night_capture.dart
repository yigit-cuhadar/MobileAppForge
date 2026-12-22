import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';

/// Why the session or [NightCapture.listen] could not start (or the
/// classifier could not load).
enum NightCaptureError { alreadyRunning, microphoneDenied, audioUnavailable }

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
    this.listening = false,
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

  /// Without the microphone: in an interruption (a call, another app's
  /// audio), or as it could not be started again.
  final bool paused;

  /// [NightCapture.listen] is on, so no night starts and nothing is
  /// recovered.
  final bool listening;
}

/// On Android, the notification of the night's microphone foreground
/// service: [title] and [text] in a quiet notification channel named
/// [channelName], which Android shows in the app's notification settings,
/// with the small icon [androidIcon]. iOS shows none.
final class CaptureNotification {
  const CaptureNotification({
    required this.channelName,
    required this.title,
    this.text,
    required this.androidIcon,
  });

  final String channelName;
  final String title;
  final String? text;

  /// The drawable resource name of the small icon, such as
  /// `ic_notification` for `res/drawable/ic_notification.xml`: white on
  /// transparent, as Android draws only its shape.
  final String androidIcon;
}

/// A sound the night's classifier names, as night log events name it
/// (`speech` includes whispering).
enum HeardKind { snoring, cough, speech }

/// A moment of [NightCapture.listen].
final class Listening {
  const Listening({required this.level, this.kinds = const {}});

  /// The mean level in dBFS since the last moment, as night logs measure
  /// `levelMean`: the mean square of the samples (full scale 1),
  /// 10 log10 of it, -120 for silence and at least -120.
  final double level;

  /// The kinds the classifier's latest result names with a confidence
  /// (0 to 1) of at least 0.6, the night's threshold, each with its
  /// confidence; several at once, or none (silence, other sounds). With
  /// the built-in classifier a result covers about the last second and
  /// comes about twice a second, so a kind stays over a few moments.
  /// Always empty on Android, which has no classifier yet.
  final Map<HeardKind, double> kinds;
}

/// The one overnight session of the process, and [listen], on iOS and
/// Android.
class NightCapture {
  const NightCapture();

  static const _channel = MethodChannel('forge_night_capture');

  /// The listenings this isolate has, by id. Ids are unique across hot
  /// restarts, so the native side never takes an old one for a new one.
  static final _listenings = <String, StreamController<Listening>>{};
  static var _lastId = 0;

  Future<bool> microphoneGranted() => _invoke<bool>('microphoneGranted');

  /// Asks for the microphone while the system still prompts; whether it
  /// is granted. iOS prompts once; Android (`RECORD_AUDIO`) until the user
  /// refuses for good (twice, or "Don't ask again"), and answers false at
  /// once after that, as for any refusal. On Android it needs an activity
  /// to ask from, else it throws a [PlatformException] (`noActivity`).
  Future<bool> requestMicrophone() => _invoke<bool>('requestMicrophone');

  /// Starts a session writing into [folder], created if missing; the log's
  /// path. Throws [NightCaptureException]. On Android it starts the
  /// microphone foreground service with [notification] first, which
  /// Android allows only while the app is visible: from the background it
  /// throws `audioUnavailable`. Without the drawable
  /// [CaptureNotification.androidIcon] it throws a [PlatformException]
  /// (`badArguments`).
  Future<String> start({
    required String folder,
    required CaptureNotification notification,
  }) => _invoke<String>('start', {
    'folder': folder,
    'notification': {
      'channel': notification.channelName,
      'title': notification.title,
      'text': notification.text,
      'icon': notification.androidIcon,
    },
  });

  /// Ends the session, if one runs. Completes once the night is complete:
  /// its sounds classified (which can take minutes after a loud night, and
  /// on iOS waits while the app is in the background) and its `end` line
  /// written. Called again meanwhile, it completes then too.
  Future<void> stop() async {
    await _invoke<void>('stop');
  }

  /// While the app plays a sound of its own from the speaker, such as an
  /// alarm: the session keeps measuring movement and sound level, but
  /// marks the epochs, whose levels hold that sound, and cuts no loud
  /// stretch; the one being cut ends at once. On iOS the session also
  /// leaves measurement mode, so the sound plays at its full level, unless
  /// that could stop the recording while the app is in the background.
  /// Unmuted, cutting goes on from that moment, on iOS some seconds later.
  /// Completes without waiting for the change of mode. Without a running
  /// session, nothing.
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
      listening: map['listening'] == true,
    );
  }

  /// While the app is in the foreground, about three times a second, the
  /// sound level and the kinds heard, until the subscription is cancelled.
  /// In the background it pauses; it goes on when the app is active again.
  ///
  /// On iOS it runs its own play-and-record audio session, in which
  /// haptics and system sounds still play, and sets back the session it
  /// found when cancelled. It names kinds with the model the next morning
  /// pass would use ([setSoundModel], else the built-in one), taken when
  /// the listening starts. On Android, which names no kinds, it records
  /// without the platform's processing where the device offers that, and
  /// needs `RECORD_AUDIO` ([requestMicrophone]).
  ///
  /// iOS and Android only: elsewhere the stream ends with a
  /// [MissingPluginException].
  ///
  /// On iOS and Android the stream ends with a [NightCaptureException]:
  /// `alreadyRunning` while a night records or any night's sounds are
  /// classified, or another listening is on, `microphoneDenied`, or
  /// `audioUnavailable` when it cannot listen, on Android also when the
  /// app has no activity in the foreground. While it listens, [start] and [recover] throw
  /// `alreadyRunning`. One listening at a time: once the subscription's
  /// cancel completes, the next may start. Each call is its own listening,
  /// and a late cancel of an earlier one never stops a later one.
  Stream<Listening> listen() {
    final id = '${DateTime.now().microsecondsSinceEpoch}-${++_lastId}';
    late final StreamController<Listening> controller;
    controller = StreamController<Listening>(
      onListen: () async {
        _channel.setMethodCallHandler(_fromPlatform);
        _listenings[id] = controller;
        try {
          await _invoke<void>('listen', {'id': id});
        } on Exception catch (error) {
          if (_listenings.remove(id) == null) return;
          controller.addError(error);
          await controller.close();
        }
      },
      onCancel: () async {
        if (_listenings.remove(id) == null) return;
        await _invoke<void>('cancel', {'id': id});
      },
    );
    return controller.stream;
  }

  /// The native side's calls while listening; "heard" answers whether the
  /// listening is still wanted.
  static Future<Object?> _fromPlatform(MethodCall call) async {
    final map = call.arguments as Map<Object?, Object?>;
    final id = map['id'];
    switch (call.method) {
      case 'heard':
        final controller = _listenings[id];
        if (controller == null) return false;
        final kinds = map['kinds'] as Map<Object?, Object?>? ?? const {};
        controller.add(
          Listening(
            level: (map['level'] as num).toDouble(),
            kinds: {
              for (final kind in HeardKind.values)
                if (kinds[kind.name] case final num confidence)
                  kind: confidence.toDouble(),
            },
          ),
        );
        return true;
      case 'listenEnded':
        final controller = _listenings.remove(id);
        if (controller == null) return null;
        controller.addError(
          _mapped(
            PlatformException(
              code: map['code'] as String,
              message: map['message'] as String?,
            ),
          ),
        );
        await controller.close();
        return null;
    }
    throw MissingPluginException(call.method);
  }

  /// The model the morning passes classify with from now on, on iOS: the
  /// Core ML sound classifier at [path] (a `.mlmodel` file, labelled as
  /// the built-in one: `snoring`, `cough`, `speech`), each event recording
  /// [id] as its `model`. A pass already running keeps its model; one that
  /// cannot load the file uses the built-in model, and records that. On
  /// Android, which has no model yet, nothing.
  Future<void> setSoundModel({required String id, required String path}) =>
      _invoke<void>('setSoundModel', {'id': id, 'path': path});

  /// Back to the built-in model (`apple-sound-v1` on iOS) for the next
  /// morning passes.
  Future<void> useBuiltInSoundModel() => _invoke<void>('setSoundModel');

  /// The built-in sound classifier's labels; none on Android.
  Future<List<String>> soundLabels() async =>
      (await _invoke<List<Object?>>('soundLabels')).cast<String>();

  /// Ends every log in [folder] that has no `end` line, except the
  /// session's that runs or finishes; throws `alreadyRunning` while
  /// [listen] listens. One without a whole `start` line is
  /// deleted. A log is cut back to just after its last newline (dropping a
  /// line a kill cut short), its sounds are classified (a failure leaves
  /// them unclassified), then it gets its end line: from its `stop` line
  /// when capture had stopped, else an `interrupted` one with the device's
  /// current UTC offset, past its last epoch and its last gap. The
  /// recovered logs' paths. On Android every sound is written as
  /// unclassified noise.
  Future<List<String>> recover(String folder) async {
    final directory = Directory(folder);
    if (!await directory.exists()) return [];
    final current = await status();
    if (current.listening) {
      throw const NightCaptureException(
        NightCaptureError.alreadyRunning,
        'Not recovered while listening',
      );
    }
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
      } on NightCaptureException catch (error) {
        // Listening began meanwhile: the log stays unended, recovered later.
        if (error.code == NightCaptureError.alreadyRunning) rethrow;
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
