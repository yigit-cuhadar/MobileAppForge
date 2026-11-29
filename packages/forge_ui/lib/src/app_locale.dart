import 'package:flutter/widgets.dart';

/// The locale `MaterialApp` is given for a chosen [languageCode]; null when
/// automatic, so it picks from the phone's languages itself.
Locale? chosenLocale(String? languageCode) => switch (languageCode) {
  final code? => Locale(code),
  null => null,
};

/// The app's language when automatic: the phone's first language among
/// [supported], else the first of [supported], the way `MaterialApp` picks
/// it.
Locale phoneLocale(List<Locale> supported) => basicLocaleListResolution(
  WidgetsBinding.instance.platformDispatcher.locales,
  supported,
);

/// The app's language with [languageCode] chosen (null: automatic), for
/// text made outside any widget, such as notifications.
Locale resolvedLocale(String? languageCode, List<Locale> supported) =>
    chosenLocale(languageCode) ?? phoneLocale(supported);
