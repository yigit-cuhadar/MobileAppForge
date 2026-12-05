import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:forge_core/forge_core.dart';

/// Whether the app may schedule alarms; [unsupported] on a platform
/// without the alarm (Android until its pass).
enum AlarmAuthorization { unsupported, notDetermined, denied, authorized }

/// Where the one alarm stands. [stopped] stays until the next [SystemAlarm.schedule]
/// or [SystemAlarm.cancel].
enum AlarmState { none, scheduled, alerting, snoozed, stopped }

/// Why an alarm call failed.
enum AlarmError {
  /// This platform has no alarm.
  unsupported,

  /// The person refused alarms.
  notAuthorized,

  /// [SystemAlarm.ringNow] with no alarm set.
  noAlarm,

  /// The system refused (its message says why).
  failed,
}

final class AlarmException implements Exception {
  const AlarmException(this.code, [this.message]);

  final AlarmError code;
  final String? message;

  @override
  String toString() => 'AlarmException(${code.name}): $message';
}

/// The system alert's texts and tint, all from the app.
class AlarmLook extends Equatable {
  const AlarmLook({
    required this.title,
    required this.stop,
    required this.snooze,
    required this.snoozed,
    required this.tint,
  });

  final String title;

  /// The stop button's label; iOS 26.1 and later label it themselves.
  final String stop;
  final String snooze;

  /// The title while snoozed.
  final String snoozed;
  final Color tint;

  @override
  List<Object?> get props => [title, stop, snooze, snoozed, tint];
}

class AlarmStatus extends Equatable {
  const AlarmStatus({
    required this.state,
    this.at,
    this.window,
    this.rangAt,
    this.snoozes = 0,
  });

  static const none = AlarmStatus(state: AlarmState.none);

  final AlarmState state;

  /// The set time; null with no alarm.
  final DateTime? at;

  /// The wake window before [at], as scheduled; null for a plain time.
  final Duration? window;

  /// When it first rang. Inferred as the time it was due when the app was
  /// not running to see it.
  final DateTime? rangAt;
  final int snoozes;

  factory AlarmStatus._fromMap(Map<Object?, Object?> map) {
    DateTime? time(Object? ms) =>
        ms is int ? DateTime.fromMillisecondsSinceEpoch(ms) : null;
    final window = map['window'];
    return AlarmStatus(
      state: AlarmState.values.byName(map['state']! as String),
      at: time(map['at']),
      window: window is int ? Duration(milliseconds: window) : null,
      rangAt: time(map['rangAt']),
      snoozes: map['snoozes'] as int? ?? 0,
    );
  }

  @override
  List<Object?> get props => [state, at, window, rangAt, snoozes];
}

/// The app's one system alarm. It rings through silent mode and Focus,
/// with the phone locked and the app closed. Stop and snooze happen in the
/// system's alert; the app learns of them through [changes] or [status].
class SystemAlarm {
  const SystemAlarm();

  static const _channel = MethodChannel('forge_alarm');
  static const _events = EventChannel('forge_alarm/status');

  static bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<AlarmAuthorization> authorization() => _authorization('authorization');

  /// Asks the person once; afterwards answers as [authorization].
  Future<AlarmAuthorization> requestAuthorization() =>
      _authorization('requestAuthorization');

  /// Sets the alarm at [at], replacing any alarm set before (which stays
  /// until the new one is in place). [window] is kept for the app's smart
  /// wake; the system alarm rings at [at] whatever happens to the app.
  /// Snooze rings it again after [snooze].
  Future<void> schedule({
    required DateTime at,
    Duration? window,
    required Duration snooze,
    required AlarmLook look,
  }) => _invoke<void>('schedule', {
    'at': at.millisecondsSinceEpoch,
    'window': window?.inMilliseconds,
    'snooze': snooze.inMilliseconds,
    'title': look.title,
    'stop': look.stop,
    'snoozeLabel': look.snooze,
    'snoozed': look.snoozed,
    'tint': look.tint.toARGB32(),
  });

  /// Rings the set alarm now instead of at its time, for smart wake. On
  /// failure it throws and the alarm stays set for its time. An alarm
  /// already ringing or snoozed is left as it is.
  Future<void> ringNow() => _invoke<void>('ringNow');

  /// Cancels the alarm, ringing or not, and forgets it.
  Future<void> cancel() async {
    if (!_supported) return;
    await _invoke<void>('cancel');
  }

  Future<AlarmStatus> status() async {
    if (!_supported) return AlarmStatus.none;
    return AlarmStatus._fromMap(await _invoke<Map<Object?, Object?>>('status'));
  }

  /// The status now, then on every change; empty where unsupported.
  Stream<AlarmStatus> get changes => _supported
      ? _events.receiveBroadcastStream().map(
          (map) => AlarmStatus._fromMap(map as Map<Object?, Object?>),
        )
      : const Stream.empty();

  Future<AlarmAuthorization> _authorization(String method) async {
    if (!_supported) return AlarmAuthorization.unsupported;
    return AlarmAuthorization.values.byName(await _invoke<String>(method));
  }

  Future<T> _invoke<T>(String method, [Object? arguments]) async {
    if (!_supported) throw const AlarmException(AlarmError.unsupported);
    try {
      return (await _channel.invokeMethod<T>(method, arguments)) as T;
    } on PlatformException catch (error) {
      final code = AlarmError.values
          .where((code) => code.name == error.code)
          .firstOrNull;
      if (code == null) rethrow;
      throw AlarmException(code, error.message);
    }
  }
}
