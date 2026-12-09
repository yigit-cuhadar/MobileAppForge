import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_night_capture/forge_night_capture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('forge_night_capture');
  const capture = NightCapture();
  const notice = CaptureNotification(
    channelName: 'c',
    title: 't',
    androidIcon: 'i',
  );
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;
  late Object? Function(MethodCall call) answer;

  setUp(() {
    calls = [];
    answer = (_) => null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return answer(call);
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  group('channel', () {
    test('start passes the folder and the notification, and returns the '
        'log path', () async {
      answer = (_) => '/n/night-20261205-231204.jsonl';
      expect(
        await capture.start(
          folder: '/n',
          notification: const CaptureNotification(
            channelName: 'Night',
            title: 'Recording',
            androidIcon: 'ic_notification',
          ),
        ),
        '/n/night-20261205-231204.jsonl',
      );
      expect(calls.single.method, 'start');
      expect(calls.single.arguments, {
        'folder': '/n',
        'notification': {
          'channel': 'Night',
          'title': 'Recording',
          'text': null,
          'icon': 'ic_notification',
        },
      });
    });

    for (final code in NightCaptureError.values) {
      test('a ${code.name} failure is a NightCaptureException', () async {
        answer = (_) => throw PlatformException(code: code.name, message: 'm');
        await expectLater(
          capture.start(folder: '/n', notification: notice),
          throwsA(
            isA<NightCaptureException>()
                .having((e) => e.code, 'code', code)
                .having((e) => e.message, 'message', 'm'),
          ),
        );
      });
    }

    test('another failure stays a PlatformException', () async {
      answer = (_) => throw PlatformException(code: 'badArguments');
      await expectLater(
        capture.start(folder: '/n', notification: notice),
        throwsA(isA<PlatformException>()),
      );
    });

    test('the microphone, stop and labels', () async {
      answer = (call) => switch (call.method) {
        'microphoneGranted' => false,
        'requestMicrophone' => true,
        'soundLabels' => ['snoring', 'cough'],
        _ => null,
      };
      expect(await capture.microphoneGranted(), isFalse);
      expect(await capture.requestMicrophone(), isTrue);
      expect(await capture.soundLabels(), ['snoring', 'cough']);
      await capture.stop();
      expect(calls.map((c) => c.method), [
        'microphoneGranted',
        'requestMicrophone',
        'soundLabels',
        'stop',
      ]);
    });

    test('setSoundsMuted passes whether sounds are muted', () async {
      await capture.setSoundsMuted(true);
      await capture.setSoundsMuted(false);
      expect(calls.map((c) => [c.method, c.arguments]), [
        [
          'setSoundsMuted',
          {'muted': true},
        ],
        [
          'setSoundsMuted',
          {'muted': false},
        ],
      ]);
    });

    test('setSoundModel passes the model, or none for the built-in', () async {
      await capture.setSoundModel(id: 'gn-2', path: '/m/gn-2.mlmodel');
      await capture.useBuiltInSoundModel();
      expect(calls.map((c) => [c.method, c.arguments]), [
        [
          'setSoundModel',
          {'id': 'gn-2', 'path': '/m/gn-2.mlmodel'},
        ],
        ['setSoundModel', null],
      ]);
    });

    test('status maps every field', () async {
      answer = (_) => {
        'running': true,
        'finishing': true,
        'logPath': '/n/a.jsonl',
        'startedAt': 1000,
        'epochs': 4,
        'lastWrite': 61000,
        'sounds': 3,
        'paused': true,
      };
      final status = await capture.status();
      expect(status.running, isTrue);
      expect(status.logPath, '/n/a.jsonl');
      expect(status.startedAt, DateTime.fromMillisecondsSinceEpoch(1000));
      expect(status.epochs, 4);
      expect(status.lastWrite, DateTime.fromMillisecondsSinceEpoch(61000));
      expect(status.finishing, isTrue);
      expect(status.sounds, 3);
      expect(status.paused, isTrue);
    });

    test('status without a session', () async {
      answer = (_) => {'running': false};
      final status = await capture.status();
      expect(status.running, isFalse);
      expect(status.finishing, isFalse);
      expect(status.logPath, isNull);
      expect(status.startedAt, isNull);
      expect(status.lastWrite, isNull);
      expect(status.epochs, 0);
      expect(status.paused, isFalse);
    });
  });

  group('listen', () {
    const codec = StandardMethodCodec();

    /// The native side calling Dart; Dart's answer.
    Future<Object?> fromPlatform(String method, Map<String, Object?> args) {
      final reply = Completer<Object?>();
      messenger.handlePlatformMessage(
        channel.name,
        codec.encodeMethodCall(MethodCall(method, args)),
        (data) =>
            reply.complete(data == null ? null : codec.decodeEnvelope(data)),
      );
      return reply.future;
    }

    Future<Object?> heard(String id, double level) =>
        fromPlatform('heard', {'id': id, 'level': level});

    List<String> ids(String method) => [
      for (final call in calls)
        if (call.method == method) (call.arguments as Map)['id'] as String,
    ];

    test('streams the level heard, without kinds as Android sends', () async {
      final moments = <Listening>[];
      final subscription = capture.listen().listen(moments.add);
      await pumpEventQueue();
      final id = ids('listen').single;
      expect(await heard(id, -42.5), isTrue);
      await heard(id, -30);
      await heard(id, -120);
      expect(moments.map((m) => m.level), [-42.5, -30, -120]);
      expect(moments.map((m) => m.kinds), everyElement(isEmpty));
      await subscription.cancel();
    });

    test('streams the kinds heard with their confidence', () async {
      final moments = <Listening>[];
      final subscription = capture.listen().listen(moments.add);
      await pumpEventQueue();
      final id = ids('listen').single;
      Future<Object?> heardKinds(double level, Map<String, Object?> kinds) =>
          fromPlatform('heard', {'id': id, 'level': level, 'kinds': kinds});
      expect(await heardKinds(-31.5, {'snoring': 0.82}), isTrue);
      await heardKinds(-25, {'speech': 0.7, 'cough': 1});
      await heardKinds(-60, {});
      await heardKinds(-40, {'noise': 0.9, 'dog': 0.95});
      expect(moments.map((m) => m.level), [-31.5, -25, -60, -40]);
      expect(moments.map((m) => m.kinds), [
        {HeardKind.snoring: 0.82},
        {HeardKind.speech: 0.7, HeardKind.cough: 1.0},
        isEmpty,
        isEmpty,
      ]);
      await subscription.cancel();
    });

    test(
      'cancelling stops that listening, and its moments are refused',
      () async {
        final subscription = capture.listen().listen((_) {});
        await pumpEventQueue();
        final id = ids('listen').single;
        await subscription.cancel();
        expect(ids('cancel'), [id]);
        expect(await heard(id, -40), isFalse);
      },
    );

    test('a listening started when the last one ended is not cancelled by '
        'it', () async {
      final second = <Listening>[];
      StreamSubscription<Listening>? next;
      capture.listen().listen(
        (_) {},
        onError: (Object _) {
          next = capture.listen().listen(second.add);
        },
      );
      await pumpEventQueue();
      final first = ids('listen').single;
      await fromPlatform('listenEnded', {
        'id': first,
        'code': 'audioUnavailable',
        'message': 'm',
      });
      await pumpEventQueue();
      final later = ids('listen').last;
      expect(later, isNot(first));
      expect(ids('cancel'), isEmpty);
      expect(await heard(later, -20), isTrue);
      expect(await heard(first, -20), isFalse);
      expect(second.single.level, -20);
      await next!.cancel();
      expect(ids('cancel'), [later]);
    });

    test('a late cancel of an earlier listening leaves the next one', () async {
      final first = capture.listen().listen((_) {});
      await pumpEventQueue();
      final cancelled = first.cancel();
      final second = capture.listen().listen((_) {});
      await cancelled;
      await pumpEventQueue();
      final [a, b] = ids('listen');
      expect(ids('cancel'), [a]);
      expect(await heard(b, -30), isTrue);
      await second.cancel();
    });

    test('refused while a night records', () async {
      answer = (call) => call.method == 'listen'
          ? throw PlatformException(code: 'alreadyRunning', message: 'm')
          : null;
      await expectLater(
        capture.listen(),
        emitsInOrder([
          emitsError(
            isA<NightCaptureException>().having(
              (e) => e.code,
              'code',
              NightCaptureError.alreadyRunning,
            ),
          ),
          emitsDone,
        ]),
      );
      expect(ids('cancel'), isEmpty);
    });

    test('listening that stops on its own ends the stream', () async {
      final stream = capture.listen();
      final ended = expectLater(
        stream,
        emitsInOrder([
          emitsError(
            isA<NightCaptureException>().having(
              (e) => e.code,
              'code',
              NightCaptureError.audioUnavailable,
            ),
          ),
          emitsDone,
        ]),
      );
      await pumpEventQueue();
      await fromPlatform('listenEnded', {
        'id': ids('listen').single,
        'code': 'audioUnavailable',
        'message': 'm',
      });
      await ended;
    });

    test('without the platform side the stream ends with its error', () async {
      messenger.setMockMethodCallHandler(channel, null);
      await expectLater(
        capture.listen(),
        emitsInOrder([emitsError(isA<MissingPluginException>()), emitsDone]),
      );
    });

    test(
      'moments of a listening this isolate does not have are refused',
      () async {
        expect(await heard('from-before-a-hot-restart', -30), isFalse);
      },
    );
  });

  group('recover', () {
    late Directory folder;
    String? runningLog;
    late bool finishing;
    late bool classifyFails;
    late List<String> classified;
    const event =
        '{"type":"event","at":3.0,"seconds":3.2,"kind":"noise","label":null,'
        '"confidence":null,"peak":-30.0,"clip":null}\n';

    const start =
        '{"type":"start","version":1,"startedAt":"2026-12-05T23:12:04.120+03:00",'
        '"epochSeconds":30,"platform":"ios","device":"iPhone18,3",'
        '"battery":0.83,"charging":true}\n';
    String epoch(int i) =>
        '{"type":"epoch","i":$i,"activity":0.0,"moves":0,'
        '"levelMean":-60.0,"levelPeak":-50.0}\n';
    const end =
        '{"type":"end","i":2,"reason":"stopped","offset":"+03:00",'
        '"battery":0.6,"charging":true}\n';

    // Written out here rather than through the package's formatting.
    final offset = DateTime.now().timeZoneOffset;
    final minutes = offset.inMinutes.abs();
    final expectedOffset =
        '${offset.isNegative ? '-' : '+'}'
        '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
        '${(minutes % 60).toString().padLeft(2, '0')}';
    String endLine(int i) =>
        '{"type":"end","i":$i,"reason":"interrupted",'
        '"offset":"$expectedOffset","battery":null,"charging":null}\n';

    setUp(() async {
      folder = await Directory.systemTemp.createTemp('night_capture_test');
      runningLog = null;
      finishing = false;
      classifyFails = false;
      classified = [];
      answer = (call) {
        if (call.method == 'classify') {
          final path = (call.arguments as Map)['logPath'] as String;
          classified.add(path);
          if (classifyFails) throw PlatformException(code: 'audioUnavailable');
          // The native pass appends its event lines.
          File(path).writeAsStringSync(event, mode: FileMode.append);
          return null;
        }
        return runningLog == null
            ? {'running': false}
            : {
                'running': !finishing,
                'finishing': finishing,
                'logPath': runningLog,
              };
      };
    });

    tearDown(() => folder.delete(recursive: true));

    Future<File> write(String name, String text) =>
        File('${folder.path}/$name').writeAsString(text);

    test('leaves a finished log alone', () async {
      final log = await write('a.jsonl', start + epoch(0) + epoch(1) + end);
      expect(await capture.recover(folder.path), isEmpty);
      expect(await log.readAsString(), start + epoch(0) + epoch(1) + end);
    });

    test('ends an unfinished log one past its last epoch', () async {
      final log = await write('a.jsonl', start + epoch(0) + epoch(1));
      expect(await capture.recover(folder.path), [log.path]);
      expect(
        await log.readAsString(),
        start + epoch(0) + epoch(1) + event + endLine(2),
      );
      final last = const LineSplitter().convert(await log.readAsString()).last;
      expect(jsonDecode(last), containsPair('reason', 'interrupted'));
    });

    test('a gap after the last epoch moves the end past it', () async {
      const gap = '{"type":"gap","fromI":2,"toI":9,"reason":"interruption"}\n';
      final log = await write('a.jsonl', start + epoch(0) + epoch(1) + gap);
      await capture.recover(folder.path);
      expect(
        await log.readAsString(),
        start + epoch(0) + epoch(1) + gap + event + endLine(9),
      );
    });

    test('an epoch after a gap ends one past it', () async {
      const gap = '{"type":"gap","fromI":0,"toI":4,"reason":"interruption"}\n';
      final log = await write('a.jsonl', start + gap + epoch(4));
      await capture.recover(folder.path);
      expect(
        await log.readAsString(),
        start + gap + epoch(4) + event + endLine(5),
      );
    });

    test('a stopped log ends with its stop line\'s values', () async {
      const stop =
          '{"type":"stop","i":2,"reason":"limit","offset":"-05:30",'
          '"battery":0.41,"charging":false}\n';
      const stopped =
          '{"type":"end","i":2,"reason":"limit","offset":"-05:30",'
          '"battery":0.41,"charging":false}\n';
      final log = await write('a.jsonl', start + epoch(0) + epoch(1) + stop);
      expect(await capture.recover(folder.path), [log.path]);
      expect(
        await log.readAsString(),
        start + epoch(0) + epoch(1) + stop + event + stopped,
      );
    });

    test('a log without epochs ends at 0', () async {
      final log = await write('a.jsonl', start);
      await capture.recover(folder.path);
      expect(await log.readAsString(), start + event + endLine(0));
    });

    test('drops a cut last line first', () async {
      final log = await write(
        'a.jsonl',
        '$start${epoch(0)}${epoch(1)}{"type":"epoch","i":2,"act',
      );
      await capture.recover(folder.path);
      expect(
        await log.readAsString(),
        start + epoch(0) + epoch(1) + event + endLine(2),
      );
    });

    test('drops a whole last line that lost its newline', () async {
      final whole = epoch(2).trimRight();
      final log = await write('a.jsonl', start + epoch(0) + epoch(1) + whole);
      await capture.recover(folder.path);
      expect(
        await log.readAsString(),
        start + epoch(0) + epoch(1) + event + endLine(2),
      );
    });

    test('skips the running session and other files', () async {
      final running = await write('a.jsonl', start + epoch(0));
      final other = await write('b.m4a', 'audio');
      final unfinished = await write('c.jsonl', start);
      runningLog = running.path;
      expect(await capture.recover(folder.path), [unfinished.path]);
      expect(await running.readAsString(), start + epoch(0));
      expect(await other.readAsString(), 'audio');
    });

    for (final (name, text) in [
      ('empty', ''),
      ('a cut start line', '{"type":"start","vers'),
      ('a first line that is no start', epoch(0)),
    ]) {
      test('deletes a log with $name', () async {
        final log = await write('a.jsonl', text);
        final good = await write('b.jsonl', start);
        expect(await capture.recover(folder.path), [good.path]);
        expect(await log.exists(), isFalse);
      });
    }

    test('classifies the cut log before its end line', () async {
      final log = await write(
        'a.jsonl',
        '$start${epoch(0)}{"type":"sound","at":3.0,"secon',
      );
      expect(await capture.recover(folder.path), [log.path]);
      expect(classified, [log.path]);
      expect(await log.readAsString(), start + epoch(0) + event + endLine(1));
    });

    test('ends the log when classifying fails', () async {
      classifyFails = true;
      final log = await write('a.jsonl', start + epoch(0));
      expect(await capture.recover(folder.path), [log.path]);
      expect(classified, [log.path]);
      expect(await log.readAsString(), start + epoch(0) + endLine(1));
    });

    test('a finished log is not classified again', () async {
      await write('a.jsonl', start + epoch(0) + end);
      await capture.recover(folder.path);
      expect(classified, isEmpty);
    });

    test('skips the session that is finishing', () async {
      final log = await write('a.jsonl', start + epoch(0));
      runningLog = log.path;
      finishing = true;
      expect(await capture.recover(folder.path), isEmpty);
      expect(classified, isEmpty);
    });

    test('refused while listening, touching nothing', () async {
      final log = await write('a.jsonl', '$start{"type":"ep');
      answer = (call) => call.method == 'status'
          ? {'running': false, 'listening': true}
          : null;
      await expectLater(
        capture.recover(folder.path),
        throwsA(
          isA<NightCaptureException>().having(
            (e) => e.code,
            'code',
            NightCaptureError.alreadyRunning,
          ),
        ),
      );
      expect(await log.readAsString(), '$start{"type":"ep');
    });

    test('stops without an end line when listening began meanwhile', () async {
      final log = await write('a.jsonl', start + epoch(0));
      answer = (call) => switch (call.method) {
        'classify' => throw PlatformException(code: 'alreadyRunning'),
        _ => {'running': false},
      };
      await expectLater(
        capture.recover(folder.path),
        throwsA(isA<NightCaptureException>()),
      );
      expect(await log.readAsString(), start + epoch(0));
    });

    test('a missing folder has nothing to recover', () async {
      expect(await capture.recover('${folder.path}/none'), isEmpty);
    });
  });
}
