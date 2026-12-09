import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:forge_core/forge_core.dart';

/// Whether the alarm may post its notification; [unsupported] on a
/// platform without the alarm.
enum AlarmNotifications { unsupported, notDetermined, denied, authorized }

/// Where the one alarm stands. [stopped] stays until the next
/// [InAppAlarm.schedule] or [InAppAlarm.cancel].
enum AlarmState { none, scheduled, alerting, snoozed, stopped }

/// Why an alarm call failed.
enum AlarmError {
  /// This platform has no alarm.
  unsupported,

  /// [InAppAlarm.ringNow] with no alarm set.
  noAlarm,

  /// The system refused, or the tone or the Android icon is missing (its
  /// message says why).
  failed,
}

final class AlarmException implements Exception {
  const AlarmException(this.code, [this.message]);

  final AlarmError code;
  final String? message;

  @override
  String toString() => 'AlarmException(${code.name}): $message';
}

/// The ringing notification's texts and, on Android, its small icon, all
/// from the app.
class AlarmLook extends Equatable {
  const AlarmLook({
    required this.title,
    required this.snooze,
    required this.stop,
    required this.channel,
    required this.androidIcon,
  });

  final String title;

  /// The Snooze action's title.
  final String snooze;

  /// The Stop action's title.
  final String stop;

  /// The name of the notification's channel in Android's settings, such as
  /// "Alarm"; iOS has none.
  final String channel;

  /// The drawable resource name of the notification's small icon on
  /// Android, such as `ic_notification` for
  /// `res/drawable/ic_notification.xml`: white on transparent, as Android
  /// draws only its shape. iOS has none.
  final String androidIcon;

  @override
  List<Object?> get props => [title, snooze, stop, channel, androidIcon];
}

/// The tone the alarm loops: an asset of the app, such as a WAV whose
/// end meets its start, and how long it takes to rise from near silence
/// to full volume.
class AlarmTone extends Equatable {
  const AlarmTone({
    required this.asset,
    this.ramp = const Duration(minutes: 1),
  });

  /// The asset's key, as declared in the app's pubspec.
  final String asset;
  final Duration ramp;

  @override
  List<Object?> get props => [asset, ramp];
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
    this.snoozeUntil,
  });

  static const none = AlarmStatus(state: AlarmState.none);

  final AlarmState state;

  /// The set time; null with no alarm.
  final DateTime? at;

  /// The wake window before [at], as scheduled; null for a plain time.
  final Duration? window;

  /// When it first rang; null when it never did.
  final DateTime? rangAt;
  final int snoozes;

  /// Whether it rings now and may be snoozed: false once the snooze limit
  /// is reached, or when a snooze would end after [snoozeUntil]. A new
  /// status comes when the deadline turns it false.
  final bool canSnooze;

  /// When the snoozed alarm rings again; null unless snoozed.
  final DateTime? ringsAgainAt;

  /// The snooze it was scheduled with; null with no alarm.
  final Duration? snooze;

  /// The snooze deadline it was scheduled with; null for none.
  final DateTime? snoozeUntil;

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
      snoozeUntil: time(map['snoozeUntil']),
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
    snoozeUntil,
  ];
}

/// The app's one alarm, rung by the app's own process: the tone through
/// the app's audio session and a time-sensitive notification with Snooze
/// and Stop (iOS), or the tone from a foreground service and a full-screen
/// notification with Snooze and Stop (Android). On iOS it rings only while
/// the process lives. Stop and snooze happen
/// in the notification, or in the app's own screen through [snooze] and
/// [cancel]; the app learns of them through [changes] or [status].
class InAppAlarm {
  const InAppAlarm();

  static const _channel = MethodChannel('forge_alarm');
  static const _events = EventChannel('forge_alarm/status');

  static bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  /// Whether the ringing notification may show.
  Future<AlarmNotifications> notifications() => _notifications('notifications');

  /// Asks the person once; afterwards answers as [notifications]. Refused,
  /// the alarm still rings, without its notification.
  Future<AlarmNotifications> requestNotifications() =>
      _notifications('requestNotifications');

  /// Opens the app's page in the system settings (on Android its
  /// notifications page), where refused notifications are turned on.
  Future<void> openSettings() => _invoke<void>('openSettings');

  /// Sets the alarm at [at], replacing any alarm set before, ringing or
  /// not. [window] is kept for the app's smart wake. Snooze rings it again
  /// after [snooze]; after [snoozeLimit] snoozes (none when null), or once
  /// a snooze would ring again after [snoozeUntil] (none when null), only
  /// Stop is offered, in the app's status and in the notification, and a
  /// Snooze still tapped is refused: the alarm rings on. An [at] more than
  /// 2 minutes in the past ends as [AlarmState.stopped] without ringing; a
  /// later one rings at once. Fails with [AlarmError.failed] when [tone]'s
  /// asset is not in the app.
  Future<void> schedule({
    required DateTime at,
    Duration? window,
    required Duration snooze,
    int? snoozeLimit,
    DateTime? snoozeUntil,
    required AlarmLook look,
    required AlarmTone tone,
  }) => _invoke<void>('schedule', {
    'at': at.millisecondsSinceEpoch,
    'window': window?.inMilliseconds,
    'snooze': snooze.inMilliseconds,
    'snoozeLimit': snoozeLimit,
    'snoozeUntil': snoozeUntil?.millisecondsSinceEpoch,
    'title': look.title,
    'snoozeLabel': look.snooze,
    'stopLabel': look.stop,
    'channel': look.channel,
    'icon': look.androidIcon,
    'tone': tone.asset,
    'ramp': tone.ramp.inMilliseconds,
  });

  /// Rings the set alarm now instead of at its time, for smart wake. An
  /// alarm already ringing or snoozed is left as it is.
  Future<void> ringNow() => _invoke<void>('ringNow');

  /// Snoozes the ringing alarm, as its notification's Snooze does; an
  /// alarm not ringing, or that may not snooze ([AlarmStatus.canSnooze]),
  /// is left as it is.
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
        // Cleared before the cancel completes: a listen meanwhile sets its own.
        onCancel: () {
          _last = null;
          final native = _native;
          _native = null;
          unawaited(native?.cancel());
        },
      );

  Future<AlarmNotifications> _notifications(String method) async {
    if (!_supported) return AlarmNotifications.unsupported;
    return AlarmNotifications.values.byName(await _invoke<String>(method));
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
