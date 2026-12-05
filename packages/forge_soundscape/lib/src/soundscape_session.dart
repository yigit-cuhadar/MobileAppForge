/// The OS audio session around playback, which the app owns.
///
/// flutter_soloud leaves the iOS `AVAudioSession` alone, and the same
/// session may be recording the night, so the app decides its category and
/// whether to release it. The engine calls [activate] before its first
/// sound and [deactivate] once it has stopped.
abstract interface class SoundscapeSession {
  Future<void> activate();

  Future<void> deactivate();
}
