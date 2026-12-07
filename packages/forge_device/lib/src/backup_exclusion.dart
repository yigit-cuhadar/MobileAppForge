import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:forge_core/forge_core.dart';

/// Keeps files out of the device's own backup. On iOS that is iCloud and
/// computer backups (`isExcludedFromBackup`); elsewhere it does nothing, as
/// Android leaves files out through the app's backup rules in its manifest.
class BackupExclusion {
  const BackupExclusion();

  static const _channel = MethodChannel('forge_device/backup');

  /// Leaves the file or folder at [path] out, a folder with all it holds,
  /// also what is added to it later. It must exist. iOS can drop the flag
  /// when it restores the app, so the app sets it again on every launch.
  Future<Result<void>> exclude(String path) async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return const Ok(null);
    return guard(() => _channel.invokeMethod<void>('exclude', path));
  }
}
