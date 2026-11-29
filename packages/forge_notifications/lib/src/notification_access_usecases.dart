import 'package:forge_core/forge_core.dart';

import 'notification_access_repository.dart';

class GetNotificationAccess implements UseCase<bool, NoParams> {
  const GetNotificationAccess(this._repository);
  final NotificationAccessRepository _repository;

  @override
  Future<Result<bool>> call(NoParams params) => _repository.allowed();
}

class RequestNotificationAccess implements UseCase<bool, NoParams> {
  const RequestNotificationAccess(this._repository);
  final NotificationAccessRepository _repository;

  @override
  Future<Result<bool>> call(NoParams params) => _repository.request();
}

class GetNotificationsAsked implements UseCase<bool, NoParams> {
  const GetNotificationsAsked(this._repository);
  final NotificationAccessRepository _repository;

  @override
  Future<Result<bool>> call(NoParams params) => _repository.askedHere();
}

class OpenNotificationSettings implements UseCase<void, NoParams> {
  const OpenNotificationSettings(this._repository);
  final NotificationAccessRepository _repository;

  @override
  Future<Result<void>> call(NoParams params) => _repository.openSettings();
}
