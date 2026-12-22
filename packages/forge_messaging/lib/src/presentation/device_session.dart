import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:forge_auth/forge_auth.dart';
import 'package:forge_core/forge_core.dart';

import '../domain/devices_usecases.dart';

/// Records this install for each user signed in: at launch, after every
/// sign-in or account switch, and when the push token changes
/// ([RecordDevice] decides whether to write). What came while [_paused] is
/// recorded after, unless the user it was for is gone.
class DeviceSession {
  DeviceSession({
    required WatchAuthUser watchAuthUser,
    required this._recordDevice,
    required WatchPushTokenChanges watchPushTokenChanges,
    required this._getCurrentUser,
    required this._paused,
  }) {
    _subscriptions = [
      watchAuthUser().map((user) => user?.id).distinct().listen((uid) {
        _uid = uid;
        if (uid != null) unawaited(_record(uid));
      }),
      watchPushTokenChanges().listen((_) => _recordAgain()),
    ];
    _paused.addListener(_recordAgain);
  }

  final RecordDevice _recordDevice;
  final GetCurrentUser _getCurrentUser;
  final ValueListenable<bool> _paused;
  late final List<StreamSubscription<Object?>> _subscriptions;
  String? _uid;

  void _recordAgain() {
    final uid = _uid;
    if (_paused.value || uid == null) return;
    // Deleted and signed out: the user stream has yet to say so.
    if (_getCurrentUser()?.id == uid) unawaited(_record(uid));
  }

  Future<void> _record(String uid) async {
    final result = await _recordDevice(uid);
    if (result.failureOrNull case final failure?) {
      Log.e('devices', 'not recorded: ${failure.message}');
    }
  }

  Future<void> cancel() async {
    _paused.removeListener(_recordAgain);
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
  }
}
