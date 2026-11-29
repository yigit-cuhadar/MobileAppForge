import 'package:flutter_test/flutter_test.dart';
import 'package:forge_notifications/forge_notifications.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'access_fakes.dart';

const _strings = NotificationPermissionStrings(
  askTitle: 'Turn on notifications?',
  allow: 'Allow',
  notNow: 'Not now',
  refusedTitle: 'Notifications are off',
  refusedMessage: 'Allow them in Settings.',
  openSettings: 'Open Settings',
  close: 'Close',
);

void main() {
  late FakeAccess device;
  late NotificationAccessCubit access;
  late int stored;

  setUp(() {
    device = FakeAccess();
    access = cubitOver(device);
    stored = 0;
  });

  tearDown(() => access.close());

  Future<void> turnOn(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => turnOnNotifying(
                context,
                access: access,
                strings: _strings,
                reason: 'To remind you.',
                store: () async => stored++,
              ),
              child: const Text('turn on'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('turn on'));
    await tester.pumpAndSettle();
  }

  testWidgets('asks in the app first, then the device', (tester) async {
    await turnOn(tester);
    expect(find.text('To remind you.'), findsOneWidget);
    expect(device.requests, 0);

    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();

    expect(device.requests, 1);
    expect(stored, 1);
    expect(find.text('Notifications are off'), findsNothing);
  });

  testWidgets('"Not now" leaves everything as it was', (tester) async {
    await turnOn(tester);

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();

    expect(device.requests, 0);
    expect(stored, 0);
  });

  testWidgets('allowed already: no question, the wish is kept', (tester) async {
    device.allowedNow = true;
    await access.check();

    await turnOn(tester);

    expect(find.text('To remind you.'), findsNothing);
    expect(stored, 1);
  });

  testWidgets('a refusal keeps the wish and offers the settings', (
    tester,
  ) async {
    device.grants = false;
    await turnOn(tester);
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();

    expect(stored, 1);
    expect(find.text('Notifications are off'), findsOneWidget);

    await tester.tap(find.text('Open Settings'));
    await tester.pumpAndSettle();

    expect(device.settingsOpened, 1);
  });

  testWidgets('a refusal closed leaves the settings shut', (tester) async {
    device.grants = false;
    await turnOn(tester);
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    expect(device.settingsOpened, 0);
  });
}
