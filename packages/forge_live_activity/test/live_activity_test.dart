import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_live_activity/forge_live_activity.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const methods = MethodChannel('forge_live_activity');
  const pressMethods = MethodChannel('forge_live_activity/presses');
  const activity = LiveActivity('timer');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;
  late bool? shows;
  late String? tapped;

  setUp(() {
    calls = [];
    shows = true;
    tapped = null;
    messenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'end':
          throw PlatformException(code: 'boom');
        case 'takeTap':
          final was = tapped;
          tapped = null;
          return was;
      }
      return shows;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(methods, null));

  group('show', () {
    final staleAt = DateTime.utc(2026, 11, 11, 18, 2);

    test('sends the content as JSON with its stale date', () async {
      final result = await activity.show({
        'title': 'Item',
        'at': 1000,
        'parts': [true, false],
        'none': null,
      }, staleAt: staleAt);

      expect(result.isOk, isTrue);
      final arguments = calls.single.arguments as Map;
      expect(calls.single.method, 'show');
      expect(arguments['id'], 'timer');
      expect(jsonDecode(arguments['json'] as String), {
        'title': 'Item',
        'at': 1000,
        'parts': [true, false],
        'none': null,
      });
      expect(arguments['staleAt'], staleAt.millisecondsSinceEpoch);
    });

    test('without a stale date sends none', () async {
      await activity.show({'title': 'Item'});
      expect((calls.single.arguments as Map)['staleAt'], isNull);
    });

    test('Live Activities turned off is a failure, to try again', () async {
      shows = false;
      final result = await activity.show({'title': 'Item'});
      expect(result.failureOrNull, isA<UnknownFailure>());
    });

    test('below iOS 16.2 (no answer) is no failure', () async {
      shows = null;
      expect((await activity.show({'title': 'Item'})).isOk, isTrue);
    });
  });

  test('a native failure is a failure, not a throw', () async {
    final result = await activity.end();
    expect(calls.single.method, 'end');
    expect(calls.single.arguments, {'id': 'timer'});
    expect(result.failureOrNull, isA<UnknownFailure>());
  });

  group('taps', () {
    Future<void> nativeSays(String method) => messenger.handlePlatformMessage(
      methods.name,
      methods.codec.encodeMethodCall(MethodCall(method)),
      (_) {},
    );

    test('the one that launched the app is taken on listening', () async {
      tapped = 'app://timer';
      final taps = <Uri>[];
      final subscription = activity.taps().listen(taps.add);
      await pumpEventQueue();
      expect(taps, [Uri.parse('app://timer')]);
      expect(calls.single.method, 'takeTap');
      await subscription.cancel();
    });

    test('a later one is taken when the plugin says so, once', () async {
      final taps = <Uri>[];
      final subscription = activity.taps().listen(taps.add);
      await pumpEventQueue();
      expect(taps, isEmpty);

      tapped = 'app://other';
      await nativeSays('tapped');
      await nativeSays('tapped');
      await pumpEventQueue();
      expect(taps, [Uri.parse('app://other')]);
      await subscription.cancel();
    });

    test(
      'a later listener keeps them when an earlier one is cancelled',
      () async {
        final first = activity.taps().listen((_) {});
        final taps = <Uri>[];
        final second = activity.taps().listen(taps.add);
        await pumpEventQueue();
        await first.cancel();

        tapped = 'app://timer';
        await nativeSays('tapped');
        await pumpEventQueue();
        expect(taps, [Uri.parse('app://timer')]);
        await second.cancel();
      },
    );
  });

  group('presses', () {
    const maxAge = Duration(minutes: 1);
    late Map<String, List<String>> kept;
    late int now;

    setUp(() {
      kept = {};
      now = DateTime.now().millisecondsSinceEpoch;
      messenger.setMockMethodCallHandler(pressMethods, (call) async {
        calls.add(call);
        return kept.remove(call.arguments) ?? <String>[];
      });
    });

    tearDown(() => messenger.setMockMethodCallHandler(pressMethods, null));

    /// Completes with whether the press was taken (the plugin keeps it
    /// otherwise).
    Future<bool> nativeSays(Object? action, {Object? at, String id = 'timer'}) {
      final answer = Completer<bool>();
      unawaited(
        messenger.handlePlatformMessage(
          pressMethods.name,
          pressMethods.codec.encodeMethodCall(
            MethodCall('press', {'id': id, 'action': action, 'at': at ?? now}),
          ),
          (reply) => answer.complete(reply != null),
        ),
      );
      return answer.future;
    }

    test('those pressed while the app did not run are taken on '
        'listening', () async {
      final extendAt = now - 20000;
      final skipAt = now - 5000;
      kept = {
        'timer': ['$extendAt:extend', '$skipAt:skip', 'soon:lost', 'nothing'],
        'other': ['$skipAt:skip'],
      };
      final presses = <LiveActivityPress>[];
      final subscription = activity.presses(maxAge: maxAge).listen(presses.add);
      await pumpEventQueue();
      expect(calls.single.method, 'takePresses');
      expect(calls.single.arguments, 'timer');
      expect(kept.keys, ['other']);
      expect([for (final press in presses) press.action], ['extend', 'skip']);
      expect(
        [for (final press in presses) press.at.millisecondsSinceEpoch],
        [extendAt, skipAt],
      );
      await subscription.cancel();
    });

    test('kept ones older than maxAge are dropped', () async {
      kept = {
        'timer': ['${now - 61000}:skip', '${now - 1000}:extend'],
      };
      final presses = <LiveActivityPress>[];
      final subscription = activity.presses(maxAge: maxAge).listen(presses.add);
      await pumpEventQueue();
      expect(presses.single.action, 'extend');
      await subscription.cancel();
    });

    test('later ones come as the plugin sends them', () async {
      final presses = <LiveActivityPress>[];
      final subscription = activity.presses(maxAge: maxAge).listen((press) {
        presses.add(press);
        press.handled();
      });
      await pumpEventQueue();
      await nativeSays('shorten');
      await nativeSays(3);
      await nativeSays('extend', at: 'now');
      await pumpEventQueue();
      expect(presses.single.action, 'shorten');
      expect(presses.single.at, DateTime.fromMillisecondsSinceEpoch(now));
      await subscription.cancel();
    });

    test('a later one older than maxAge is dropped and answered', () async {
      final presses = <LiveActivityPress>[];
      final subscription = activity.presses(maxAge: maxAge).listen(presses.add);
      await pumpEventQueue();
      var answered = false;
      unawaited(
        nativeSays('skip', at: now - 61000).then((_) => answered = true),
      );
      await pumpEventQueue();
      expect(presses, isEmpty);
      expect(answered, isTrue);
      await subscription.cancel();
    });

    test('the plugin is answered once the press is handled', () async {
      final presses = <LiveActivityPress>[];
      final subscription = activity.presses(maxAge: maxAge).listen(presses.add);
      await pumpEventQueue();
      var answered = false;
      unawaited(nativeSays('extend').then((_) => answered = true));
      await pumpEventQueue();
      expect(presses.single.action, 'extend');
      expect(answered, isFalse);
      presses.single.handled();
      await pumpEventQueue();
      expect(answered, isTrue);
      await subscription.cancel();
    });

    test('each goes to its own activity\'s listener', () async {
      const other = LiveActivity('other');
      final timer = <String>[];
      final others = <String>[];
      final timerSubscription = activity.presses(maxAge: maxAge).listen((p) {
        timer.add(p.action);
        p.handled();
      });
      final otherSubscription = other.presses(maxAge: maxAge).listen((p) {
        others.add(p.action);
        p.handled();
      });
      await pumpEventQueue();
      expect(await nativeSays('extend'), isTrue);
      expect(await nativeSays('pause', id: 'other'), isTrue);
      expect(timer, ['extend']);
      expect(others, ['pause']);

      await otherSubscription.cancel();
      expect(await nativeSays('skip'), isTrue);
      expect(timer, ['extend', 'skip']);
      await timerSubscription.cancel();
    });

    test('one of an id nobody listens to is left to the plugin to '
        'keep', () async {
      final subscription = activity
          .presses(maxAge: maxAge)
          .listen((p) => p.handled());
      await pumpEventQueue();
      expect(await nativeSays('pause', id: 'other'), isFalse);
      await subscription.cancel();
    });

    test('a later listener of an id keeps them when an earlier one is '
        'cancelled', () async {
      final first = activity.presses(maxAge: maxAge).listen((_) {});
      final presses = <String>[];
      final second = activity.presses(maxAge: maxAge).listen((p) {
        presses.add(p.action);
        p.handled();
      });
      await pumpEventQueue();
      await first.cancel();
      expect(await nativeSays('extend'), isTrue);
      expect(presses, ['extend']);
      await second.cancel();
    });

    test('each id keeps its own maxAge', () async {
      const other = LiveActivity('other');
      final timer = <String>[];
      final others = <String>[];
      final timerSubscription = activity
          .presses(maxAge: const Duration(seconds: 10))
          .listen((p) {
            timer.add(p.action);
            p.handled();
          });
      final otherSubscription = other.presses(maxAge: maxAge).listen((p) {
        others.add(p.action);
        p.handled();
      });
      await pumpEventQueue();
      await nativeSays('skip', at: now - 20000);
      await nativeSays('pause', at: now - 20000, id: 'other');
      expect(timer, isEmpty);
      expect(others, ['pause']);
      await timerSubscription.cancel();
      await otherSubscription.cancel();
    });
  });
}
