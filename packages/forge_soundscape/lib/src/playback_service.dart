import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// On Android, a foreground service of type `mediaPlayback` with its
/// notification, which keeps the app's sounds playing with the screen off
/// and the app in the background; elsewhere nothing. Android 12 and later
/// start one only while the app is visible: start it as playback starts
/// from the app's screen, and stop it once playback has stopped.
///
/// Not needed while another foreground service of the app runs (a night's
/// microphone service): one is enough to keep the process.
class PlaybackService {
  const PlaybackService();

  static const _channel = MethodChannel('forge_soundscape');

  static bool get _android => defaultTargetPlatform == TargetPlatform.android;

  /// Starts the service, or updates its notification: [title] and [text]
  /// in a quiet notification channel named [channelName], which Android
  /// shows in the app's notification settings, with the small icon
  /// [androidIcon]: the drawable resource name, such as `ic_notification`
  /// for `res/drawable/ic_notification.xml`, white on transparent, as
  /// Android draws only its shape. Throws a [PlatformException]
  /// `notAllowed` when the system refuses it, `badArguments` when the app
  /// has no such drawable.
  Future<void> start({
    required String channelName,
    required String title,
    String? text,
    required String androidIcon,
  }) async {
    if (!_android) return;
    await _channel.invokeMethod<void>('startService', {
      'channel': channelName,
      'title': title,
      'text': text,
      'icon': androidIcon,
    });
  }

  /// Stops the service; nothing when it does not run.
  Future<void> stop() async {
    if (!_android) return;
    await _channel.invokeMethod<void>('stopService');
  }
}
