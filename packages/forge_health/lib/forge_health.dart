/// Daily step counts, workouts, sleep and the night's vitals from Apple
/// Health (iOS) and Health Connect (Android), read only, or a deterministic
/// fake.
///
/// Register `HealthModule()` (`HealthModule(readsSleep: true)` to read
/// sleep and vitals) for the platform store or
/// `HealthModule.fake(FakeHealthSteps(...))` for tests and simulators.
/// An app's domain layer imports `package:forge_health/domain.dart`, the
/// same models and use cases without Flutter.
///
/// ## Flow
///
/// 1. `GetHealthAvailability`: on [HealthAvailability.notInstalled] offer
///    `OpenHealthSettings`, which opens the Health Connect store page; on
///    [HealthAvailability.unsupported] hide the feature.
/// 2. `RequestHealthPermission` when steps are first needed: one sheet for
///    steps, workouts and heart rate (iOS shows no second sheet right after
///    the first), answering for steps. Android answers
///    [HealthPermission.granted] or [HealthPermission.denied]; after two
///    refusals Health Connect shows no dialog, so offer `OpenHealthSettings`.
///    iOS always answers [HealthPermission.undetermined]: HealthKit hides
///    read access, and a refusal reads as zero steps, so say where to allow
///    access next to a zero count.
/// 3. `GetStepsOn` and `GetDailySteps` by local calendar day, at most
///    `maxStepDays` per call. Android without access fails with
///    `PermissionFailure`. Re-read on app resume: the user can change access
///    in settings at any time.
///
/// 4. Workouts have their own access, asked for in step 2:
///    `GetWorkoutsPermission`, then `GetHealthWorkouts` by local calendar
///    day. The same answers as for steps apply; on iOS a refusal reads as
///    no workouts. Heart rate is optional: without it a workout has no
///    average.
///
/// 5. Sleep, with `readsSleep`, also has its own access, asked for in step 2:
///    `GetSleepPermission`, then `GetSleepNights` by local wake day. A
///    night belongs to the day it ends: [buildNight] takes one source's
///    longest run of sleep that ends in [nightWindow], after 18:00 the day
///    before up to 18:00 that day. On iOS a refusal reads as no nights.
///    In-bed time is never sleep: an iPhone without a watch records only
///    in-bed time, which makes no night (an app measures those users
///    itself). A night's in-bed time comes from every source, since the
///    iPhone records it while the watch records the stages.
///    `GetSleepVitals` for a night's `start` to `end`: heart rate, heart
///    rate variability, breathing rate, blood oxygen and (iOS only) wrist
///    temperature, each null when not measured or not allowed. iOS records
///    variability as SDNN, Health Connect as RMSSD. iOS reads by start
///    time, so a measurement that began before the night is not counted;
///    wrist temperature is read from 12 hours earlier and kept when it
///    overlaps the night.
///
/// Health Connect reads only 30 days before the permission was first
/// granted, and only while the app is in the foreground. It names a
/// workout's or a night's source by package name only, and has no
/// stationary bike kind the plugin maps (it reads as
/// [HealthWorkoutType.other]). Sleep stages of a Health Connect session that
/// began more than 24 hours before a read's start are missed.
///
/// ## App setup (health 14.0)
///
/// iOS (15+): the HealthKit capability on the Runner target (Signing &
/// Capabilities; it adds the `com.apple.developer.healthkit` entitlement and
/// must be enabled on the App ID), and in `ios/Runner/Info.plist` the app's
/// own reason for reading steps:
/// ```xml
/// <key>NSHealthShareUsageDescription</key>
/// <string>...</string>
/// ```
/// Reading only needs no `NSHealthUpdateUsageDescription`. Workouts, sleep
/// and vitals add no iOS setup; the same reason covers them.
///
/// Android: `minSdk = 26` (Health Connect itself needs Android 9+; older
/// devices report [HealthAvailability.unsupported]), `compileSdk = 37` with
/// AGP 9.1+ and Gradle 9.3.1+ (the plugin's Health Connect client needs
/// them), and `MainActivity`
/// extending `FlutterFragmentActivity`, which the permission dialog needs:
/// ```kotlin
/// class MainActivity : FlutterFragmentActivity()
/// ```
/// `android/app/src/main/AndroidManifest.xml`:
/// ```xml
/// <manifest>
///   <uses-permission android:name="android.permission.health.READ_STEPS"/>
///   <!-- Asked for with steps, for workouts: -->
///   <uses-permission android:name="android.permission.health.READ_EXERCISE"/>
///   <uses-permission android:name="android.permission.health.READ_DISTANCE"/>
///   <uses-permission android:name="android.permission.health.READ_TOTAL_CALORIES_BURNED"/>
///   <uses-permission android:name="android.permission.health.READ_HEART_RATE"/>
///   <!-- With readsSleep, for sleep and vitals: -->
///   <uses-permission android:name="android.permission.health.READ_SLEEP"/>
///   <uses-permission android:name="android.permission.health.READ_HEART_RATE_VARIABILITY"/>
///   <uses-permission android:name="android.permission.health.READ_RESPIRATORY_RATE"/>
///   <uses-permission android:name="android.permission.health.READ_OXYGEN_SATURATION"/>
///   <queries>
///     <package android:name="com.google.android.apps.healthdata"/>
///     <intent>
///       <action android:name="androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE"/>
///     </intent>
///   </queries>
///   <application>
///     <activity android:name=".MainActivity" ...>
///       <!-- Android 13 and older: Health Connect's privacy policy link. -->
///       <intent-filter>
///         <action android:name="androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE"/>
///       </intent-filter>
///     </activity>
///     <!-- Android 14 and later: the same link. -->
///     <activity-alias
///       android:name="ViewPermissionUsageActivity"
///       android:exported="true"
///       android:targetActivity=".MainActivity"
///       android:permission="android.permission.START_VIEW_PERMISSION_USAGE">
///       <intent-filter>
///         <action android:name="android.intent.action.VIEW_PERMISSION_USAGE"/>
///         <category android:name="android.intent.category.HEALTH_PERMISSIONS"/>
///       </intent-filter>
///     </activity-alias>
///   </application>
/// </manifest>
/// ```
/// Both links open `MainActivity`, which should then show the app's privacy
/// policy. Google Play also requires the Health apps declaration in Play
/// Console before release, listing every type read (steps, and for
/// workouts exercise, distance, total calories and heart rate; with
/// `readsSleep` also sleep, heart rate variability, respiratory rate and
/// oxygen saturation). The one request asks for all of them, so declare
/// each even when the app reads only steps.
library;

export 'src/data/fake_health_steps.dart';
export 'src/domain/health_models.dart';
export 'src/domain/health_steps.dart';
export 'src/domain/health_usecases.dart';
export 'src/domain/sleep_models.dart';
export 'src/domain/sleep_night.dart' show buildNight, nightWindow, sleepJoinGap;
export 'src/health_module.dart';
