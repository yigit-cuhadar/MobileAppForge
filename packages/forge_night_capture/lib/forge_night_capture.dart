/// An overnight microphone and motion session that writes a night log, on
/// iOS and Android.
///
/// - [NightCapture]: the microphone permission, starting and stopping the
///   one session, its [CaptureStatus], the built-in sound classifier's
///   labels, and [NightCapture.recover] for logs a killed app left
///   unfinished.
/// - [NightCapture.listen]: in the foreground and outside a night, the
///   live sound level and, on iOS, the kinds the night's classifier hears
///   ([HeardKind]), for a moment of listening in the app (onboarding).
///   iOS and Android; on Android the kinds stay empty until it has a
///   classifier.
/// - The session is native: it keeps running and writing while no Dart
///   runs. Every 30 seconds an epoch of movement (accelerometer) and sound
///   level; loud stretches are cut into short files, except while the
///   app mutes that ([NightCapture.setSoundsMuted]) for a sound of its
///   own, such as an alarm. When the night ends (stop, the 14-hour
///   limit, or recovery) and the microphone is off, a classifier names
///   each stretch, and each keeps its file as a clip. On iOS the
///   classifier needs the app in the foreground: a night
///   stopped while the app is in the background is classified when it is
///   next active. It writes night log version 1, documented in
///   forge_sleep's `NightLog`, into the folder the app passes, writable
///   while the phone is locked; on iOS excluded from backup.
/// - On Android there is no classifier yet: every stretch is written as
///   noise marked `"unclassified":true` with the model `none`, as iOS
///   writes a file it failed to classify, so training learns nothing from
///   it; each keeps its clip. The start line's `platform` is `android` and
///   its `device` the maker and model.
/// - The audio session (iOS): play-and-record while the night records, in
///   measurement mode except while the app plays a sound of its own
///   ([NightCapture.setSoundsMuted]), which that mode would play far below
///   its level. The recording comes first, as a change of mode may stop it
///   and iOS may refuse to start it again in the background. So a mode
///   refused is tried again at later epochs, and in the background the
///   mode changes only in a direction the recording was seen to run on
///   through, on the present audio route; else the session keeps its mode
///   until the app is in front. To see both, a night goes to the default
///   mode and back in its first seconds, and a sound playing then is quiet
///   for one of them.
/// - Where the microphone cannot be started again in the background, silence
///   plays until it is back or the app is in front, except in an
///   interruption (iOS): without either, iOS would suspend the app, and an
///   alarm that rings from its process would not ring. The epochs go on
///   with their movement meanwhile, as in an interruption; only those the
///   process was suspended in are a gap.
/// - What happened to the audio is told in the night log's `note` lines and
///   in the device's log (iOS, subsystem `forge_night_capture`).
/// - When the night ends (stop, the 14-hour limit, or a start that
///   fails) the session is set back as the night found it at its start,
///   whatever interruptions, route changes or media services resets came
///   between. Only a session the app had not set (`soloAmbient`) is
///   deactivated, so other apps' audio resumes; one the app had set stays
///   active, as something of the app's may still play through it. An
///   interruption only pauses the night; recovery runs in a new process,
///   whose session was never set.
/// - Android: the session runs in a microphone foreground service with its
///   notification ([CaptureNotification]), started from the visible app,
///   and records at 16 kHz. No wake lock: the recording keeps the CPU
///   awake. Capture pauses (a gap) while another app's capture silences it
///   (a call) or the recording breaks and cannot be opened again; every
///   epoch boundary tries again. A process the system kills leaves its log
///   to [NightCapture.recover].
/// - Clips: every loud stretch keeps its file, up to 2000 a night. They
///   grow with the night's sound, about 11 KB a second on iOS and 8 KB on
///   Android (some 25 MB on a night of 600 stretches), and the package
///   never deletes them: the app removes the clips it does not keep and a
///   night's folder with it.
///
/// ## App setup (iOS 18 and later, Swift Package Manager)
///
/// `Info.plist`:
/// - `UIBackgroundModes` with `audio`: the recording keeps the app alive
///   while the phone is locked.
/// - `NSMicrophoneUsageDescription`: the app's reason for listening.
///
/// ## Android setup
///
/// The package declares `RECORD_AUDIO`, `FOREGROUND_SERVICE`,
/// `FOREGROUND_SERVICE_MICROPHONE` and its service, and asks for the
/// microphone through [NightCapture.requestMicrophone], from the app's
/// activity. The app:
/// - declares the `microphone` foreground service to Google Play;
/// - asks for `POST_NOTIFICATIONS` (Android 13 and later), else the
///   service's notification is not shown, though the night records;
/// - excludes the night folder from backup in its own rules
///   (`android:dataExtractionRules`);
/// - has the notification's small icon [CaptureNotification.androidIcon]:
///   a white-on-transparent drawable at `res/drawable/<androidIcon>.xml`
///   (or `.png`), kept from resource shrinking by `res/raw/keep.xml`:
///   `<resources xmlns:tools="http://schemas.android.com/tools" tools:keep="@drawable/<androidIcon>"/>`.
library;

export 'src/night_capture.dart';
