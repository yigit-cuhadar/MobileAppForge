import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:forge_core/forge_core.dart';

import 'notification_access_usecases.dart';

class NotificationAccessState extends Equatable {
  const NotificationAccessState({this.allowed, this.asked});

  /// Whether the device lets the app notify; null until known.
  final bool? allowed;

  /// Whether this device was asked; a device never asked reads as not
  /// allowed. Null until known.
  final bool? asked;

  @override
  List<Object?> get props => [allowed, asked];
}

/// Whether the device lets the app notify, and the ways to change it.
/// Nothing is known until [check], which the app calls at start and on
/// resume. Apps that act once notifications are allowed extend it and
/// override [check] and [allow].
class NotificationAccessCubit extends Cubit<NotificationAccessState> {
  NotificationAccessCubit({
    required this._getAccess,
    required this._requestAccess,
    required this._getAsked,
    required this._openSettings,
  }) : super(const NotificationAccessState());

  final GetNotificationAccess _getAccess;
  final RequestNotificationAccess _requestAccess;
  final GetNotificationsAsked _getAsked;
  final OpenNotificationSettings _openSettings;

  /// Asks the device to let the app notify, unless it already does; whether
  /// it does.
  Future<bool> allow() async {
    if (state.allowed == true) return true;
    final result = await _requestAccess(const NoParams());
    if (result.failureOrNull case final failure?) {
      Log.e('notifications', 'permission not asked: ${failure.message}');
    }
    final allowed = result.valueOrNull ?? false;
    if (!isClosed) {
      emit(NotificationAccessState(allowed: allowed, asked: true));
    }
    return allowed;
  }

  Future<void> openSettings() async {
    final result = await _openSettings(const NoParams());
    if (result.failureOrNull case final failure?) {
      Log.e('notifications', 'settings not opened: ${failure.message}');
    }
  }

  /// Reads whether the device lets the app notify and, unless it does,
  /// whether it was asked.
  Future<void> check() async {
    final result = await _getAccess(const NoParams());
    if (result.failureOrNull case final failure?) {
      Log.e('notifications', 'permission unknown: ${failure.message}');
    }
    final allowed = result.valueOrNull;
    final asked = allowed == true
        ? true
        : (await _getAsked(const NoParams())).valueOrNull;
    if (isClosed) return;
    emit(NotificationAccessState(allowed: allowed, asked: asked));
  }
}
