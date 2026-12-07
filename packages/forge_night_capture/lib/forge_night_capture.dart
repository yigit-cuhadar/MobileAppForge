/// An overnight microphone and motion session that writes a night log.
/// iOS only, except the microphone's permission and [NightCapture.listen],
/// which also run on Android.
///
/// - [NightCapture]: the microphone permission, starting and stopping the
///   one session, its [CaptureStatus], the built-in sound classifier's
///   labels, and [NightCapture.recover] for logs a killed app left
///   unfinished.
/// - [NightCapture.listen]: in the foreground and outside a night, the
///   live sound level, for a moment of listening in the app (onboarding).
///   iOS and Android.
/// - The session is native: it keeps running and writing while no Dart
///   runs. Every 30 seconds an epoch of movement (accelerometer) and sound
///   level; loud stretches are cut into short files, except while the
///   app mutes that ([NightCapture.setSoundsMuted]) for a sound of its
///   own, such as an alarm. When the night ends (stop, the 14-hour
///   limit, or recovery) and the microphone is off, a classifier names
///   each stretch, and each keeps its file as a clip. The classifier
///   needs the app in the foreground: a night
///   stopped while the app is in the background is classified when it is
///   next active. It writes night log version 1, documented in
///   forge_sleep's `NightLog`, into the folder the app passes, excluded
///   from backup and writable while the phone is locked.
/// - The audio session: play-and-record in measurement mode while the
///   night records. When it ends (stop, the 14-hour limit, or a start that
///   fails) the session is set back as the night found it at its start,
///   whatever interruptions, route changes or media services resets came
///   between. Only a session the app had not set (`soloAmbient`) is
///   deactivated, so other apps' audio resumes; one the app had set stays
///   active, as something of the app's may still play through it. An interruption only pauses the
///   night; recovery runs in a new process, whose session was never set.
/// - Clips: every loud stretch keeps its file, up to 2000 a night. They
///   grow with the night's sound, about 11 KB a second (some 25 MB on a
///   night of 600 stretches), and the package never deletes them: the app
///   removes the clips it does not keep and a night's folder with it.
///
/// ## App setup (iOS 26, Swift Package Manager)
///
/// `Info.plist`:
/// - `UIBackgroundModes` with `audio`: the recording keeps the app alive
///   while the phone is locked.
/// - `NSMicrophoneUsageDescription`: the app's reason for listening.
///
/// ## Android setup
///
/// Only the microphone's permission ([NightCapture.microphoneGranted],
/// [NightCapture.requestMicrophone]) and [NightCapture.listen] run on
/// Android. The package declares `RECORD_AUDIO` and asks for it through
/// [NightCapture.requestMicrophone], from the app's activity.
library;

export 'src/night_capture.dart';
