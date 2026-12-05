import 'dart:async';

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
    this.canSnooze = false,
    this.ringsAgainAt,
    this.snooze,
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

  /// Whether it rings now and its alert offers snooze: false once the
  /// snooze limit is reached.
  final bool canSnooze;

  /// When the snoozed alarm rings again; null unless snoozed.
  final DateTime? ringsAgainAt;

  /// The snooze it was scheduled with; null with no alarm.
  final Duration? snooze;

  factory AlarmStatus._fromMap(Map<Object?, Object?> map) {
    DateTime? time(Object? ms) =>
        ms is int ? DateTime.fromMillisecondsSinceEpoch(ms) : null;
    Duration? length(Object? ms) =>
        ms is int ? Duration(milliseconds: ms) : null;
    return AlarmStatus(
      state: AlarmState.values.byName(map['state']! as String),
      at: time(map['at']),
      window: length(map['window']),
      rangAt: time(map['rangAt']),
      snoozes: map['snoozes'] as int? ?? 0,
      canSnooze: map['canSnooze'] as bool? ?? false,
      ringsAgainAt: time(map['ringsAgainAt']),
      snooze: length(map['snooze']),
    );
  }

  @override
  List<Object?> get props => [
    state,
    at,
    window,
    rangAt,
    snoozes,
    canSnooze,
    ringsAgainAt,
    snooze,
  ];
}

/// The app's one system alarm. It rings through silent mode and Focus,
/// with the phone locked and the app closed. Stop and snooze happen in the
/// system's alert, or in the app's own screen through [snooze] and
/// [cancel]; the app learns of them through [changes] or [status].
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
  /// Snooze rings it again after [snooze]. After [snoozeLimit] snoozes
  /// (none when null) the alert offers only Stop; that takes the app's
  /// process running when the last snooze happens, as it does while a night
  /// is measured.
  Future<void> schedule({
    required DateTime at,
    Duration? window,
    required Duration snooze,
    int? snoozeLimit,
    required AlarmLook look,
  }) => _invoke<void>('schedule', {
    'at': at.millisecondsSinceEpoch,
    'window': window?.inMilliseconds,
    'snooze': snooze.inMilliseconds,
    'snoozeLimit': snoozeLimit,
    'title': look.title,
    'stop': look.stop,
    'snoozeLabel': look.snooze,
    'snoozed': look.snoozed,
    'tint': look.tint.toARGB32(),
  });

  /// Rings the set alarm now instead of at its time, for smart wake. On
  /// failure it throws and the alarm stays set for its time. An alarm
  /// already ringing or snoozed is left as it is. It runs only while the
  /// app's process is alive: in the background something must keep it
  /// running, such as the app's own audio session during a measured night.
  Future<void> ringNow() => _invoke<void>('ringNow');

  /// Snoozes the ringing alarm, as its alert's Snooze does; an alarm not
  /// ringing, or past its snooze limit ([AlarmStatus.canSnooze]), is left
  /// as it is.
  Future<void> snooze() => _invoke<void>('snooze');

  /// Cancels the alarm, ringing or not, and forgets it.
  Future<void> cancel() async {
    if (!_supported) return;
    await _invoke<void>('cancel');
  }

  Future<AlarmStatus> status() async {
    if (!_supported) return AlarmStatus.none;
    return AlarmStatus._fromMap(await _invoke<Map<Object?, Object?>>('status'));
  }

  /// The status now, then on every change; empty where unsupported. Any
  /// number of listeners share one native stream.
  Stream<AlarmStatus> get changes {
    if (!_supported) return const Stream.empty();
    return Stream.multi((listener) {
      final last = _last;
      if (last != null) listener.add(last);
      final subscription = _shared.stream.listen(
        listener.add,
        onError: listener.addError,
      );
      listener.onCancel = subscription.cancel;
    });
  }

  /// The latest status while anyone listens.
  static AlarmStatus? _last;
  static StreamSubscription<Object?>? _native;
  static final StreamController<AlarmStatus> _shared =
      StreamController<AlarmStatus>.broadcast(
        onListen: () =>
            _native = _events.receiveBroadcastStream().listen((map) {
              final status = AlarmStatus._fromMap(map as Map<Object?, Object?>);
              _last = status;
              _shared.add(status);
            }, onError: _shared.addError),
        onCancel: () async {
          _last = null;
          await _native?.cancel();
          _native = null;
        },
      );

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
