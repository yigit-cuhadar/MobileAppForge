import 'package:flutter/widgets.dart';

/// The locale `MaterialApp` is given for a chosen [languageCode], resolved
/// among [supported] as `MaterialApp` resolves it (`pt` gives `pt_BR` when
/// that is the one supported; a code not supported, the first of
/// [supported]), so text made outside widgets matches the screens. Null
/// when automatic, so it picks from the phone's languages itself.
Locale? chosenLocale(String? languageCode, List<Locale> supported) =>
    switch (languageCode) {
      final code? => basicLocaleListResolution([Locale(code)], supported),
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
    chosenLocale(languageCode, supported) ?? phoneLocale(supported);
