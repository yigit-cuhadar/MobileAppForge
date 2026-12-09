/// Layered ambient sound over flutter_soloud: a mix of loop and scatter
/// layers changed live without a gap, and a sleep timer that fades out.
///
/// ## Main pieces
///
/// - [SoundLayer]: a [LoopLayer] crossfades at random between seamless
///   takes so no cycle is heard; a [ScatterLayer] plays one of many
///   one-shots at random gaps, volumes and pans, never the same one twice
///   running; a [MixLayer.gapScale] spaces its shots further apart or
///   closer, live. The app builds them from its own manifest; files are
///   absolute paths of OGG Vorbis or FLAC files on the device. Loop takes
///   stream from disk; one-shots load into memory. A file that cannot be
///   opened (missing, or unreadable, as under iOS data protection while
///   locked) fails the call that loads it with a `NotFoundFailure`, which
///   is no proof the file is gone; any other load failure (a corrupt or
///   partial file) with an `UnknownFailure`. A streamed take that cannot
///   be opened while playing is skipped at its layer's next turn, and
///   logged.
/// - [SoundscapeEngine] plays a list of [MixLayer]s: [SoundscapeEngine.play],
///   [SoundscapeEngine.add], [SoundscapeEngine.remove],
///   [SoundscapeEngine.setVolume], [SoundscapeEngine.setGapScale],
///   [SoundscapeEngine.setTimer], [SoundscapeEngine.stop], and
///   [SoundscapeEngine.states]. Every call that can fail returns a
///   `Result`.
/// - [SoundscapeSession]: the OS audio session, which the app implements.
/// - [SoundscapeTiming]: the timer's and a stop's fades.
/// - [PlaybackService]: on Android, the foreground service that keeps the
///   sounds playing in the background; the app's session starts and stops
///   it.
///
/// Each layer plays through its own flutter_soloud bus, and fades scale
/// those buses: flutter_soloud's global volume is never touched, so the
/// app's other flutter_soloud sounds are left alone.
///
/// ## App setup
///
/// iOS, `ios/Runner/Info.plist`, to play on with the phone locked:
/// ```xml
/// <key>UIBackgroundModes</key>
/// <array><string>audio</string></array>
/// ```
/// While playing, the output device is kept running between sounds, which
/// keeps the app awake in the background.
///
/// Android: the plugin's manifest declares [PlaybackService] (type
/// `mediaPlayback`) and its permissions, `FOREGROUND_SERVICE` and
/// `FOREGROUND_SERVICE_MEDIA_PLAYBACK`. The app's [SoundscapeSession]
/// starts it in `activate`, while the app is visible, unless another of
/// its foreground services runs, and stops it in `deactivate`. Without a
/// foreground service, Android 17 silences an app's audio in the
/// background. The notification's small icon is the app's drawable named
/// by `androidIcon` in [PlaybackService.start], white on transparent at
/// `res/drawable/<androidIcon>.xml` (or `.png`), kept from resource
/// shrinking by `res/raw/keep.xml`:
/// `<resources xmlns:tools="http://schemas.android.com/tools" tools:keep="@drawable/<androidIcon>"/>`.
///
/// The [SoundscapeSession] the app passes sets the `AVAudioSession`: to play
/// with the silent switch on and the screen locked, the `playback` category;
/// beside a night recording, the recorder's `playAndRecord` with
/// `mixWithOthers`, and no deactivation while the recorder runs. A session
/// category set while recording can stop the recording, so the app gives
/// the engine a session that agrees with whatever else holds it.
///
/// ## Checked only on a device
///
/// These are untried; none is claimed to work until checked on a phone:
/// - Playback through flutter_soloud while the iOS session also records
///   (`playAndRecord`, `mixWithOthers`, `measurement` mode): both run, the
///   recording keeps its level, and nothing is heard in it that should not.
/// - Starting and stopping a soundscape while a recording runs, in both
///   orders, with neither interrupting the other.
/// - Playback with the screen locked through a whole timer, including a
///   scatter layer's silences, and the 30-second fade at the end.
/// - A phone call or another app's audio interrupting playback, and
///   playback coming back after it.
/// - Crossfades between takes, a streamed take passing its end and
///   looping, and changes to the mix, without a click or a gap.
/// - Android with the screen off: playback lasting the night under
///   [PlaybackService], its notification, and a start refused from the
///   background.
/// - A full mix of streamed stereo takes, nine layers, playing through the
///   night with the phone locked: no dropout when a take loops or a
///   crossfade opens a file, and its memory and battery.
library;

export 'src/playback_service.dart';
export 'src/schedule.dart' show SoundscapeTiming;
export 'src/sound_layer.dart';
export 'src/soundscape_engine.dart';
export 'src/soundscape_session.dart';
export 'src/soundscape_state.dart';
