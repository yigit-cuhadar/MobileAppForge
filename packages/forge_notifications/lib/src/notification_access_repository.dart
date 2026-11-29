import 'package:forge_core/forge_core.dart';

import 'notifications.dart';
import 'notifications_asked_marker.dart';

/// Whether the device lets the app notify, and the ways to change it.
abstract interface class NotificationAccessRepository {
  /// Whether the device lets the app notify.
  Future<Result<bool>> allowed();

  /// Asks the device to let the app notify; whether it may.
  Future<Result<bool>> request();

  /// Whether this device was asked to let the app notify; until then
  /// [allowed] reads false too.
  Future<Result<bool>> askedHere();

  /// Opens the system settings of the app's notifications.
  Future<Result<void>> openSettings();
}

/// [NotificationAccessRepository] over the app's [Notifications], waiting
/// until they are initialised; every request is noted in [_asked].
class DeviceNotificationAccess implements NotificationAccessRepository {
  const DeviceNotificationAccess(this._notifications, this._asked);

  final Future<Notifications> _notifications;
  final NotificationsAskedMarker _asked;

  @override
  Future<Result<bool>> allowed() async =>
      (await (await _notifications).status()).map(
        (permission) => permission == NotificationPermission.granted,
      );

  @override
  Future<Result<bool>> request() async {
    final result = (await (await _notifications).request()).map(
      (permission) => permission == NotificationPermission.granted,
    );
    // A failure only logs, as asking again is harmless.
    if (result.isOk) {
      if ((await _asked.set()).failureOrNull case final failure?) {
        Log.e('notifications', 'not remembered as asked: ${failure.message}');
      }
    }
    return result;
  }

  @override
  Future<Result<bool>> askedHere() => _asked.exists();

  @override
  Future<Result<void>> openSettings() async =>
      (await _notifications).openSettings();
}
