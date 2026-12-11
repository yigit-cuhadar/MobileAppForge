import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_firebase/forge_firebase.dart';
import 'package:forge_notifications/forge_notifications.dart';

import '../domain/language_topics.dart';
import '../domain/topic_repository.dart';

/// [TopicRepository] over FCM topics. Messages arrive as notification
/// messages: the system shows them while the app is in the background; in
/// front, this shows them as local notification [notificationId] on
/// [channel], a newer one replacing it. Taps on either add the message's
/// payload to [_taps]: its `data.link` when it has one, else [tapPayload].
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
  var _listening = false;

  @override
  Future<Result<bool>> follow(String language, {String? segment}) =>
      guard(() async {
        await _listen();
        // Off in the native config, so devices that never allow
        // notifications get no push token.
        await _messaging.setAutoInitEnabled(true);
        if (!await _hasToken()) return false;
        for (final other in _topics.languages) {
          if (other == language) continue;
          await _messaging.unsubscribeFromTopic(_topics.topic(other));
          for (final each in _topics.segments) {
            await _messaging.unsubscribeFromTopic(
              _topics.topic(other, segment: each),
            );
          }
        }
        await _messaging.subscribeToTopic(_topics.topic(language));
        if (segment == null) return true;
        for (final other in _topics.segments) {
          if (other == segment) continue;
          await _messaging.unsubscribeFromTopic(
            _topics.topic(language, segment: other),
          );
        }
        await _messaging.subscribeToTopic(
          _topics.topic(language, segment: segment),
        );
        return true;
      }, mapper: mapFirebaseError);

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
