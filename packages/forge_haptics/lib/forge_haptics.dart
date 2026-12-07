/// Haptic taps and short custom patterns over haptic_kit, behind one
/// app-wide switch.
///
/// ## Main pieces
///
/// - [HapticPlayer]: [HapticPlayer.tap] plays a ready-made [HapticTap];
///   [HapticPlayer.play] plays a [HapticPattern], replacing one still
///   running; [HapticPlayer.stop] stops it. [HapticPlayer.enabled] is the
///   app's switch: bind it to the app's setting; turned off, nothing reaches
///   the platform and a running pattern stops. On a device without haptics,
///   or a platform haptic_kit does not support, every call does nothing, and
///   no call throws.
/// - [HapticPattern]: [HapticEvent]s in time order, each a tap or a
///   continuous vibration with an intensity and a sharpness (0 to 1); a tap
///   takes [HapticEvent.tapLength], and intensity 0 plays nothing. The
///   app builds its own from a list of events, or from
///   [HapticPattern.buzz] (sharp, full strength) and [HapticPattern.wave]
///   (soft, gliding from one strength to another), joined with
///   [HapticPattern.then] and made weaker with [HapticPattern.scaled].
///   A continuous texture under a gesture is a short soft event at the
///   current strength, played again on each step of the gesture.
/// - [HapticsModule] registers [KitHapticPlayer] as the [HapticPlayer] in
///   `sl`. Tests give [FakeHapticPlayer], which records what it played.
///
/// ## App setup
///
/// None for playback: haptic_kit declares Android's `VIBRATE` permission
/// and links Core Haptics on iOS. While the app records audio, iOS mutes
/// haptics unless the app's `AVAudioSession` sets
/// `setAllowHapticsAndSystemSoundsDuringRecording(true)`.
///
/// ## Checked only on a device
///
/// These are untried; none is claimed to work until checked on a phone:
/// - A [HapticPattern.wave] feels like one smooth vibration, not steps, on
///   iOS (back-to-back Core Haptics events) and on Android (a waveform).
/// - Whether patterns play with the system's haptics setting turned off
///   (iOS: System Haptics; Android: touch feedback). The ready-made taps
///   follow it (on Android through `View.performHapticFeedback`); Core
///   Haptics and Android waveforms may not.
/// - On Android the ready-made taps feel like the light tap and the
///   selection tick they stand for (newer feedback constants from Android
///   11 and 14, older ones before).
/// - A pattern played often, such as one per gesture step, replaces the
///   last one without a gap or a click.
/// - [HapticPlayer.stop] cuts a running wave at once on both platforms.
/// - On an Android phone without amplitude control, a pattern plays as
///   taps with its rhythm intact, a continuous vibration or a wave as one
///   tap at its start ([HapticPattern.toTaps], [KitHapticPlayer]).
library;

export 'src/fake_haptic_player.dart';
export 'src/haptic_pattern.dart';
export 'src/haptic_player.dart';
export 'src/haptics_module.dart';
export 'src/kit_haptic_player.dart';
