# Release

Credentials, device checks and getting a build to testers. Ids, device names
and account facts of this machine are in `LOCAL.md` at the forge root; the
app's own targets, secrets and prerequisites are under Operations in its
`SPEC.md`.

## Credentials

- Secrets live in the macOS Keychain behind `tools/secret.sh` (`set <NAME>`
  prompts the owner, `get <NAME>` is used only inside a command). Functions'
  secrets live in each Firebase project (`firebase functions:secrets:set`).
- A Google access token for the Firebase projects:
  `GOOGLE_ACCESS_TOKEN="$(tools/google_token.sh)" <command>`. It belongs to
  the account the Firebase CLI is logged in as; do not rely on `gcloud`,
  which may be another account. Scripts that reach a project read that
  variable; it also opens Google and Firebase REST APIs the CLI has no
  command for (Firestore, Identity Toolkit, FCM, service usage).
- Deploy to a `-prod` project only at the owner's word, unless the app's
  SPEC names a standing exception.

## On the simulator

One simulator, iOS, debug or profile against `-dev`. To see Analytics events
without DebugView: turn debug mode on once (`xcrun simctl spawn booted
defaults write <bundle id> /google/measurement/debug_mode -bool YES`, the
same for `/google/firebase/debug_mode`), then stream `xcrun simctl spawn
booted log stream --level debug --predicate 'eventMessage CONTAINS
"[FirebaseAnalytics]"'`; "Logging event" lines are the events. Reserved
event names (`notification_open`, `app_exception`, `error`, …) throw inside
firebase_analytics and never arrive. `xcrun simctl push` with
`"gcm.message_id"` in the payload reaches the push tap handler. HealthKit
permissions cannot be reset on the simulator.

## On the owner's phone

In a worktree, one build at a time:

1. `flutter build ios --profile` (dev project), or `--release` for prod with
   the app's `--dart-define`s. Signing needs Xcode's account session alive;
   when it has expired the owner signs in again under Xcode › Settings ›
   Accounts. A first build with a new capability runs `xcodebuild …
   -allowProvisioningUpdates` once from `ios/`.
2. `xcrun devicectl device install app --device <id from LOCAL.md>
   build/ios/iphoneos/Runner.app`; retry on tunnel errors, phone unlocked
   and near. The owner opens the app; remote launch is refused.
3. Delete `build/` and the worktree's `DerivedData/Runner-*` entry.

Never a debug build on the phone: it cannot reach the Dart VM and hangs on
the splash screen. Check an install with `devicectl device info apps
--json-output`. Native failures show only in the device log: the owner runs
`sudo log collect --device-udid <id> --last 10m --output <path>`, read with
`/usr/bin/log show <path>`.

## TestFlight

1. From the forge root, in an up-to-date checkout of the app's `main`:
   `tools/ios_upload.sh <app dir> <app dir>/ios/Firebase/prod/GoogleService-Info.plist <flutter build args>`.
   It archives, sends the dSYMs to Crashlytics and uploads with the App
   Store Connect API key from the Keychain (`ASC_API_KEY_P8`, `ASC_KEY_ID`,
   `ASC_ISSUER_ID`). Flutter's own export failing with "No Accounts" is
   expected; the script uses the archive. The build number is `main`'s
   commit count (`git rev-list --count`), not `pubspec.yaml`'s, so no PR
   bumps it and `git rev-list --reverse main | sed -n <build>p` names the
   build's commit. Flutter puts the Swift packages in `build/ios/SourcePackages`;
   a Crashlytics run-script phase that looks only under DerivedData fails the
   archive: let it also try
   `$SRCROOT/../build/ios/SourcePackages/checkouts/firebase-ios-sdk/Crashlytics/run`.
   That phase's `upload-symbols --build-phase` never ends and lingers idle;
   the script's own upload after the archive is the one that counts ("Successfully
   uploaded Crashlytics symbols"). By hand: `<that folder>/upload-symbols -gsp <prod plist>
   -p ios build/ios/archive/Runner.xcarchive/dSYMs`; kill the lingering one before deleting `build/`.
2. Processing takes about 15 minutes. Then delete the build files as above.

A version's store entries go in through the API from the app's `store/`
files, each tool with `--dry-run` first: `tools/asc_listing.py` (names,
subtitles, descriptions, keywords, URLs), `tools/asc_screenshots.py`,
`tools/asc_subscriptions.py` (the subscriptions' names from the app's ARB
plan labels and their description per locale) and `tools/asc_app_info.py`
(categories and the age rating answers, from
`store/app_store_app_info.json`). App Privacy has no API: the owner
answers it on the website (the app's page › App Privacy), from
`store/app_store_declarations.txt`.

After an app's first release, `tools/asc_analytics.py request <app id>`
starts its App Store analytics reports once, and `funnel <app id>` then
shows where downloads come from (source, territory, product page,
campaign). Custom product pages are defined in a JSON file in the app's
`store/` and created, with their promotional texts and search keywords, by
`tools/asc_pages.py` (`--dry-run` first); their screenshots go up with
`tools/asc_screenshots.py --page`. A page may only take keywords that are in
the live version's keyword field of that locale, so keywords are assigned
after the version carrying them is live. Submitting pages for review has no
tool.

Submitting a version for review: price, content rights, review notes and the
build can be set through the App Store Connect API; the regulated medical
device declaration and attaching an app's first subscriptions to the version
exist only on the website. An agent prepares the submission and submits it,
through the API or on the website in the owner's Chrome, only on the owner's
word: it asks once, right before pressing submit.

Changing the build of a version still waiting for review goes through the
API (an ES256 JWT, audience `appstoreconnect-v1`, from the same Keychain
key), and the queue starts again:

1. Read the waiting `reviewSubmissions` of the app and its items with
   `include=appStoreVersion,subscriptionVersion,subscriptionGroupVersion`;
   note every item's id. First subscriptions are not items of their own:
   they are a `subscriptionGroupVersion` and one `subscriptionVersion` each.
2. Cancel it (`PATCH reviewSubmissions/<id>`, `canceled: true`) and wait for
   `COMPLETE`; the version turns `DEVELOPER_REJECTED`.
3. Set the new build (`PATCH appStoreVersions/<id>/relationships/build`); it
   must be `VALID` with its encryption answer set.
4. Create a `reviewSubmission` for the app, add one `reviewSubmissionItem`
   per noted item (the version, the group version, each subscription
   version), then `PATCH` it with `submitted: true`. A
   `subscriptionSubmissions` POST fails here with "no pending version".

A rejected version is sent again after its fix is uploaded: set the new
build through the API as in step 3 above, then on the website open the
version page, press Update Review and Continue, and on its submission
(App Review) press Resubmit to App Review. The API's `submitted: true` on
the rejected submission answers "Version is not ready to be submitted"
until Update Review has run.

## Google Play

An app's upload key is made once, straight into the Keychain:
`ANDROID_UPLOAD_KEYSTORE_<pubspec name>` (base64 of a PKCS12 keystore, alias
`upload`) and `ANDROID_UPLOAD_KEYSTORE_PASSWORD_<pubspec name>`. The app's
`android/app/build.gradle.kts` signs release builds from the gitignored
`android/key.properties` when it exists, else with the debug key. Play App
Signing holds the key the store signs with; the upload key's SHA is not the
one Firebase needs for Google sign-in in release: that is the app signing
key's, under Play Console › Test and release › App integrity.

1. The owner creates the app in Play Console and invites the service
   account behind `PLAY_SERVICE_ACCOUNT_JSON` under Users and permissions.
2. From the forge root, on the app's `main`:
   `tools/android_upload.sh <app dir> none <flutter build args>` builds the
   first bundle; the owner uploads it to Internal testing, since the API
   cannot reach an app without one. After that
   `tools/android_upload.sh <app dir> <track> <flutter build args>` builds
   and sends it (`internal`, `alpha` for closed testing, `production`).
   Until the app is first published its releases can only be drafts, which
   the owner rolls out in Play Console.
3. Delete the app's `build/`.

Emulator checks run on the Android emulator against `-dev`, one at a time
like the simulator, with `flutter run --profile`.
