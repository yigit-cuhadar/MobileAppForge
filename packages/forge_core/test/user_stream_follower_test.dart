import 'dart:async';

import 'package:forge_core/forge_core.dart';
import 'package:test/test.dart';

void main() {
  late StreamController<String?> users;
  late Map<String, StreamController<int>> streams;
  late List<String?> userEvents;
  late List<int> values;
  late List<Object> errors;
  late int watches;

  UserStreamFollower<int> follower({
    Duration retryDelay = const Duration(seconds: 1),
  }) => UserStreamFollower<int>(
    userIds: users.stream,
    watch: (uid) {
      watches++;
      return (streams[uid] = StreamController<int>()).stream;
    },
    onUser: userEvents.add,
    onData: values.add,
    logTag: 'test',
    onError: errors.add,
    retryDelay: retryDelay,
  );

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  setUp(() {
    users = StreamController<String?>();
    streams = {};
    userEvents = [];
    values = [];
    errors = [];
    watches = 0;
  });

  test('follows the signed-in user, also to none, once per change', () async {
    final f = follower();
    users
      ..add('a')
      ..add('a');
    await settle();
    streams['a']!.add(1);
    await settle();
    expect(userEvents, ['a']);
    expect(values, [1]);
    expect((f.uid, watches), ('a', 1));

    users.add(null);
    await settle();
    streams['a']!.add(2);
    await settle();
    expect(userEvents, ['a', null]);
    expect(values, [1]);
    expect(f.uid, isNull);
    await f.cancel();
  });

  test('a failed stream is followed again after the retry delay', () async {
    final f = follower(retryDelay: const Duration(milliseconds: 10));
    users.add('a');
    await settle();
    streams['a']!.addError(StateError('dropped'));
    await settle();
    expect(errors, hasLength(1));
    expect(watches, 1);

    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(watches, 2);
    streams['a']!.add(3);
    await settle();
    expect(values, [3]);
    await f.cancel();
  });

  test(
    'resume follows a failed stream at once, a live one not again',
    () async {
      final f = follower(retryDelay: const Duration(hours: 1));
      users.add('a');
      await settle();
      f.resume();
      expect(watches, 1);

      streams['a']!.addError(StateError('dropped'));
      await settle();
      f.resume();
      expect(watches, 2);
      await f.cancel();
    },
  );

  test('cancel stops the user and value streams', () async {
    final f = follower();
    users.add('a');
    await settle();
    await f.cancel();
    expect(users.hasListener, isFalse);
    expect(streams['a']!.hasListener, isFalse);
  });
}
