import 'package:forge_core/forge_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/install_marker.dart';

/// Keeps the mark in shared preferences (NSUserDefaults on iOS and macOS),
/// which an uninstall clears.
class PreferencesInstallMarker implements InstallMarker {
  const PreferencesInstallMarker(this._preferences);

  final SharedPreferencesAsync _preferences;

  static const _key = 'forge_auth.installed';

  @override
  Future<Result<bool>> isMarked() =>
      guard(() async => await _preferences.getBool(_key) ?? false);

  @override
  Future<Result<void>> mark() => guard(() => _preferences.setBool(_key, true));
}
