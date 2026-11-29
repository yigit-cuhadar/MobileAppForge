import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final dispatcher = TestWidgetsFlutterBinding.instance.platformDispatcher;
  tearDown(dispatcher.clearLocalesTestValue);
  const supported = [Locale('en'), Locale('tr'), Locale('pt')];

  test('automatic leaves the choice to the phone; a chosen one is set', () {
    expect(chosenLocale(null, supported), isNull);
    expect(chosenLocale('en', supported), const Locale('en'));
    expect(chosenLocale('tr', supported), const Locale('tr'));
  });

  test('a chosen language resolves to the supported one, as MaterialApp '
      'does', () {
    const regional = [Locale('en', 'US'), Locale('pt', 'BR')];
    expect(chosenLocale('pt', regional), const Locale('pt', 'BR'));
    expect(resolvedLocale('pt', regional), const Locale('pt', 'BR'));
  });

  test('a chosen language not supported gets the first one', () {
    expect(chosenLocale('ko', supported), const Locale('en'));
    expect(resolvedLocale('ko', supported), const Locale('en'));
  });

  test('automatic is the phone\'s first language the app has', () {
    dispatcher.localesTestValue = const [
      Locale('ru', 'RU'),
      Locale('tr', 'TR'),
      Locale('en', 'US'),
    ];
    expect(phoneLocale(supported), const Locale('tr'));
    expect(resolvedLocale(null, supported), const Locale('tr'));
    expect(resolvedLocale('en', supported), const Locale('en'));
  });

  test('a regional phone language gets the app\'s language', () {
    dispatcher.localesTestValue = const [Locale('pt', 'PT')];
    expect(resolvedLocale(null, supported), const Locale('pt'));
  });

  test('a phone in none of the app\'s languages gets the first one', () {
    dispatcher.localesTestValue = const [Locale('ru', 'RU')];
    expect(phoneLocale(supported), const Locale('en'));
    expect(resolvedLocale(null, supported), const Locale('en'));
    expect(resolvedLocale('tr', supported), const Locale('tr'));
  });
}
