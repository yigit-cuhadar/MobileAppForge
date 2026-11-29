import 'dart:async';

import 'package:forge_core/forge_core.dart';
import 'package:test/test.dart';

void main() {
  test('listens again after an error and reports the failure', () async {
    var watches = 0;
    final failures = <Failure>[];
    final values = <int>[];
    final listener = RetryingListener<int>(
      watch: () {
        watches++;
        return watches == 1
            ? Stream.error(const NetworkFailure())
            : Stream.value(watches);
      },
      onData: values.add,
      onFailure: failures.add,
      firstRetryDelay: const Duration(milliseconds: 10),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(failures, [const NetworkFailure()]);
    expect(values, [2]);
    await listener.cancel();
  });

  test('wraps a non-Failure error and retry listens at once', () async {
    var watches = 0;
    final failures = <Failure>[];
    final listener = RetryingListener<int>(
      watch: () {
        watches++;
        return Stream.error(StateError('boom'));
      },
      onData: (_) {},
      onFailure: failures.add,
      firstRetryDelay: const Duration(hours: 1),
    );
    await Future<void>.delayed(Duration.zero);
    listener.retry();
    await Future<void>.delayed(Duration.zero);
    expect(watches, 2);
    expect(failures, everyElement(isA<UnknownFailure>()));
    await listener.cancel();
  });

  test('newRequestId gives 20 letters and digits, new each time', () {
    final id = newRequestId();
    expect(id, matches(RegExp(r'^[A-Za-z0-9]{20}$')));
    expect(newRequestId(), isNot(id));
  });
}
