import 'package:forge_core/forge_core.dart';
import 'package:forge_notifications/forge_notifications.dart';

/// A device whose answers the tests set.
class FakeAccess implements NotificationAccessRepository {
  bool allowedNow = false;
  bool asked = false;
  bool grants = true;
  Result<bool>? requestFailure;
  int requests = 0;
  int settingsOpened = 0;

  @override
  Future<Result<bool>> allowed() async => Ok(allowedNow);

  @override
  Future<Result<bool>> askedHere() async => Ok(asked);

  @override
  Future<Result<bool>> request() async {
    requests++;
    if (requestFailure case final failure?) return failure;
    asked = true;
    allowedNow = grants;
    return Ok(allowedNow);
  }

  @override
  Future<Result<void>> openSettings() async {
    settingsOpened++;
    return const Ok(null);
  }
}

NotificationAccessCubit cubitOver(NotificationAccessRepository device) =>
    NotificationAccessCubit(
      getAccess: GetNotificationAccess(device),
      requestAccess: RequestNotificationAccess(device),
      getAsked: GetNotificationsAsked(device),
      openSettings: OpenNotificationSettings(device),
    );
