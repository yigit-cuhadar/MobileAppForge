import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_firebase/forge_firebase.dart';
import 'package:forge_notifications/forge_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/language_topics.dart';
import '../domain/topic_repository.dart';

/// [TopicRepository] over FCM topics. Messages arrive as notification
/// messages: the system shows them while the app is in the background; in
/// front, this shows them as local notification [notificationId] on
/// [channel], a newer one replacing it. Taps on either add the message's
/// payload to [_taps]: its `data.link` when it has one, else [tapPayload].
///
/// The topics the device may follow are kept in [_preferences], so only
/// those are left when the language or the segment changes. With none kept
/// (a new install, or one that followed before they were), it may follow
/// any: all are left once.
class FcmTopicRepository implements TopicRepository {
  FcmTopicRepository(
    this._messaging,
    this._topics, {
    required this.notificationId,
    required this.channel,
    required this.tapPayload,
    required this._onMessage,
    required Stream<RemoteMessage> onMessageOpenedApp,
    required this._notifications,
    required this._taps,
    required this._preferences,
  }) : _onOpened = onMessageOpenedApp;

  final FirebaseMessaging _messaging;
  final LanguageTopics _topics;
  final int notificationId;
  final NotificationChannel channel;
  final String tapPayload;
  final Stream<RemoteMessage> _onMessage;
  final Stream<RemoteMessage> _onOpened;
  final Future<Notifications> _notifications;
  final NotificationTaps _taps;
  final SharedPreferencesAsync _preferences;
  var _listening = false;

  /// The follow before, ended either way: each reads and writes the kept
  /// topics, and the last one asked for must be the last one done.
  Future<void> _before = Future.value();

  @override
  Future<Result<bool>> follow(String language, {String? segment}) {
    final followed = _before.then((_) => _follow(language, segment));
    _before = followed.then((_) {}, onError: (Object _) {});
    return followed;
  }

  Future<Result<bool>> _follow(String language, String? segment) =>
      guard(() async {
        await _listen();
        // Off in the native config, so devices that never allow
        // notifications get no push token.
        await _messaging.setAutoInitEnabled(true);
        if (!await _hasToken()) return false;
        await _moveTo(language, segment);
        return true;
      }, mapper: mapFirebaseError);

  Future<void> _moveTo(String language, String? segment) async {
    final wanted = {
      _topics.topic(language),
      if (segment != null) _topics.topic(language, segment: segment),
    };
    final kept = await _preferences.getStringList(_followedKey);
    final followed = {
      ...?kept,
      if (kept == null)
        for (final each in _topics.languages) ..._topicsOf(each),
      ...wanted,
    };
    Future<void> keep() =>
        _preferences.setStringList(_followedKey, followed.toList());
    // Kept first: a subscription that seems to fail may have been made.
    await keep();
    // Each time, kept or not: a new push token follows nothing.
    for (final topic in wanted) {
      await _messaging.subscribeToTopic(topic);
    }
    final staying = segment == null ? _topicsOf(language).toSet() : wanted;
    (Object, StackTrace)? failed;
    for (final topic in followed.difference(staying)) {
      try {
        await _messaging.unsubscribeFromTopic(topic);
        followed.remove(topic);
        await keep();
      } catch (error, stack) {
        failed ??= (error, stack);
      }
    }
    if (failed case (final error, final stack)?) {
      Error.throwWithStackTrace(error, stack);
    }
  }

  String get _followedKey => 'forge_messaging.followed.${_topics.prefix}';

  List<String> _topicsOf(String language) => [
    _topics.topic(language),
    for (final segment in _topics.segments)
      _topics.topic(language, segment: segment),
  ];

  Future<void> _listen() async {
    if (_listening) return;
    _listening = true;
    _onMessage.listen(_show);
    _onOpened.listen((message) => _taps.add(_payloadOf(message)));
    if (await _messaging.getInitialMessage() case final message?) {
      _taps.add(_payloadOf(message));
    }
  }

  /// The app checks the link before it opens anything.
  String _payloadOf(RemoteMessage message) => switch (message.data['link']) {
    final String link when link.isNotEmpty => link,
    _ => tapPayload,
  };

  /// iOS has no push token without APNs, and topics cannot be followed
  /// without one. Android without Play services fails to subscribe instead.
  Future<bool> _hasToken() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return true;
    if (await _messaging.getAPNSToken() != null) return true;
    Log.d('messaging', 'no APNs token; topics not followed');
    return false;
  }

  Future<void> _show(RemoteMessage message) async {
    final notification = message.notification;
    final title = notification?.title;
    final body = notification?.body;
    if (title == null && body == null) return;
    final result = await (await _notifications).show(
      notificationId,
      title: title ?? '',
      body: body ?? '',
      payload: _payloadOf(message),
      channel: channel,
    );
    if (result.failureOrNull case final failure?) {
      Log.e('messaging', 'not shown: ${failure.message}');
    }
  }
}
