import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:forge_core/forge_core.dart';

/// A button on the Live Activity pressed without opening the app. The app
/// may have been woken for it alone and be put back to sleep once it is
/// answered, so [handled] is called once it is applied and what follows
/// from it is done (at most [LiveActivity.pressWait] is waited for).
final class LiveActivityPress {
  LiveActivityPress(this.action, {DateTime? at, this._onHandled})
    : at = at ?? DateTime.now();

  /// The app's name for the button, as its intent passes it.
  final String action;

  /// When the button was pressed, which is earlier than the app hears of
  /// it when it did not run.
  final DateTime at;
  final void Function()? _onHandled;

  void handled() => _onHandled?.call();
}

/// One of the app's Live Activities on iOS 16.2+, the one named [id]; below
/// that nothing shows and nothing fails. Only for iOS: there is no other
/// platform side.
///
/// Each id has at most one activity, and every call acts only on its id's,
/// so activities of different ids show side by side. The extension gets the
/// id as `ForgeLiveActivityAttributes.id` and draws by it.
class LiveActivity {
  const LiveActivity(this.id);

  /// The app's name for this activity; it must not change between
  /// versions, or one left from an older version is never ended.
  final String id;

  static const _channel = MethodChannel('forge_live_activity');
  static const _presses = MethodChannel('forge_live_activity/presses');

  /// How long a press is waited for before it is answered anyway.
  static const pressWait = Duration(seconds: 5);

  /// The listeners to presses, by id; the channel's handler is set while
  /// there is one.
  /// The channel's handler of taps while one listens.
  static Future<void> Function(MethodCall call)? _tapHandler;

  static final _pressListeners =
      <String, Future<void> Function(Object? arguments)>{};

  /// Starts the activity or updates the one running with [content], which
  /// the extension decodes as JSON (dates as milliseconds since the
  /// epoch). From [staleAt] on the activity is stale, so the extension can
  /// draw it differently by itself while the app does not run. Fails with
  /// Live Activities turned off, or while the app may not start one (not
  /// in front), so it is worth trying again.
  ///
  /// With none running, because the user swiped it away or iOS ended it
  /// after 8 hours, it starts a new one, also with the content shown
  /// before. The app is not told when that happens, so one that keeps an
  /// activity up calls this again, unchanged content included, whenever
  /// it comes to the front.
  Future<Result<void>> show(
    Map<String, Object?> content, {
    DateTime? staleAt,
  }) => guard(() async {
    final shown = await _channel.invokeMethod<bool>('show', {
      'id': id,
      'json': jsonEncode(content),
      'staleAt': staleAt?.millisecondsSinceEpoch,
    });
    if (shown == false) {
      throw const UnknownFailure('Live Activity not shown: turned off');
    }
  });

  /// Removes the activity, if any.
  Future<Result<void>> end() =>
      guard(() => _channel.invokeMethod<void>('end', {'id': id}));

  /// Taps that open the app through a widgetURL (the plugin's `tapURLs`),
  /// each with the URL tapped, of whichever activity it was, not only this
  /// one's; including the one that launched the app; for one listener in
  /// the app. The plugin keeps the last tap until it is taken: taken when
  /// listening starts and whenever the plugin says one came.
  Stream<Uri> taps() {
    late final StreamController<Uri> controller;
    Future<void> take() async {
      try {
        final tapped = await _channel.invokeMethod<String>('takeTap');
        final url = tapped == null ? null : Uri.tryParse(tapped);
        if (url != null) controller.add(url);
      } on PlatformException catch (error) {
        Log.e('live_activity', 'Tap not taken: ${error.message}');
      }
    }

    Future<void> handler(MethodCall call) async {
      if (call.method == 'tapped') await take();
    }

    // One closure, so a later listener is told apart.
    final onTap = handler;
    controller = StreamController(
      onListen: () {
        _tapHandler = onTap;
        _channel.setMethodCallHandler(onTap);
        unawaited(take());
      },
      onCancel: () {
        // A later listener replaced this one: it stays.
        if (!identical(_tapHandler, onTap)) return;
        _tapHandler = null;
        _channel.setMethodCallHandler(null);
      },
    );
    return controller.stream;
  }

  /// This activity's buttons pressed, each with the time it was pressed;
  /// for one listener per id. Those pressed more than [maxAge] ago are
  /// dropped, so a press kept for long is never applied to what shows
  /// later.
  ///
  /// A press reaches Dart at once while Flutter runs and this id's presses
  /// are listened to, the app in front or suspended in the background. One
  /// that launched the app in the background did not start Flutter (no
  /// scene, so no engine): the activity shows `contentAfterPress` at once
  /// and the press is kept until this next listens, which may be only when
  /// the user opens the app. So are those pressed before this listened;
  /// all kept ones of this id are taken when listening starts, oldest
  /// first.
  Stream<LiveActivityPress> presses({required Duration maxAge}) {
    late final StreamController<LiveActivityPress> controller;
    bool fresh(DateTime at) => DateTime.now().difference(at) <= maxAge;
    Future<void> takeKept() async {
      try {
        final kept = await _presses.invokeListMethod<String>('takePresses', id);
        for (final entry in kept ?? const <String>[]) {
          // "<milliseconds since the epoch>:<action>".
          final split = entry.indexOf(':');
          final ms = split < 0 ? null : int.tryParse(entry.substring(0, split));
          if (ms == null) continue;
          final at = DateTime.fromMillisecondsSinceEpoch(ms);
          if (!fresh(at)) continue;
          controller.add(LiveActivityPress(entry.substring(split + 1), at: at));
        }
      } on PlatformException catch (error) {
        Log.e('live_activity', 'Presses not taken: ${error.message}');
      }
    }

    Future<void> listener(Object? arguments) async {
      if (arguments is! Map) return;
      final action = arguments['action'];
      final ms = arguments['at'];
      if (action is! String || ms is! int) return;
      final at = DateTime.fromMillisecondsSinceEpoch(ms);
      if (!fresh(at)) return;
      final handled = Completer<void>();
      controller.add(
        LiveActivityPress(
          action,
          at: at,
          onHandled: () {
            if (!handled.isCompleted) handled.complete();
          },
        ),
      );
      await handled.future.timeout(pressWait, onTimeout: () {});
    }

    // One closure, so a later listener of the same id is told apart.
    final onPress = listener;
    controller = StreamController(
      onListen: () {
        _pressListeners[id] = onPress;
        _presses.setMethodCallHandler(_onPressCall);
        unawaited(takeKept());
      },
      onCancel: () {
        // A later listener of the same id replaced this one: it stays.
        if (!identical(_pressListeners[id], onPress)) return;
        _pressListeners.remove(id);
        if (_pressListeners.isEmpty) _presses.setMethodCallHandler(null);
      },
    );
    return controller.stream;
  }

  /// A press of an id nobody listens to is answered as not implemented, so
  /// the plugin keeps it until its listener comes.
  static Future<void> _onPressCall(MethodCall call) async {
    if (call.method != 'press') return;
    final arguments = call.arguments;
    final id = arguments is Map ? arguments['id'] : null;
    final listener = _pressListeners[id];
    if (listener == null) throw MissingPluginException();
    await listener(arguments);
  }
}
