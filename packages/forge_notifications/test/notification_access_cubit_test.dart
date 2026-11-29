import 'package:flutter_test/flutter_test.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_notifications/forge_notifications.dart';

import 'access_fakes.dart';

void main() {
  late FakeAccess device;
  late NotificationAccessCubit cubit;

  setUp(() {
    device = FakeAccess();
    cubit = cubitOver(device);
  });

  tearDown(() => cubit.close());

  test('nothing is known until checked', () async {
    expect(cubit.state, const NotificationAccessState());

    device.allowedNow = true;
    await cubit.check();

    expect(
      cubit.state,
      const NotificationAccessState(allowed: true, asked: true),
    );
  });

  test('a device never asked reads as not asked until it is', () async {
    await cubit.check();
    expect(
      cubit.state,
      const NotificationAccessState(allowed: false, asked: false),
    );

    device.grants = false;
    expect(await cubit.allow(), isFalse);

    expect(
      cubit.state,
      const NotificationAccessState(allowed: false, asked: true),
    );
  });

  test('allowing asks the device and keeps its answer', () async {
    await cubit.check();

    expect(await cubit.allow(), isTrue);

    expect(device.requests, 1);
    expect(
      cubit.state,
      const NotificationAccessState(allowed: true, asked: true),
    );
  });

  test('allowed already: nothing is asked', () async {
    device.allowedNow = true;
    await cubit.check();

    expect(await cubit.allow(), isTrue);

    expect(device.requests, 0);
  });

  test('a failed request reads as refused', () async {
    device.requestFailure = const Err(UnknownFailure('no'));

    expect(await cubit.allow(), isFalse);

    expect(
      cubit.state,
      const NotificationAccessState(allowed: false, asked: true),
    );
  });

  test('opens the system settings', () async {
    await cubit.openSettings();

    expect(device.settingsOpened, 1);
  });
}
