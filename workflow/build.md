# Build

## Scaffold (once per app)

1. `tools/new_app.sh <name> <org> --team=<id> --github`, the Apple team
   from `LOCAL.md` — confirm the repo name with the user first; it creates
   a private GitHub repo. Add `--macos` for a Mac app: it shares the iOS
   bundle id, so one App ID, one Firebase app and one purchase cover both.
   The app starts with email and, on iOS and macOS, Sign in with Apple
   (Android would need a Services ID), Settings (Help & feedback, analytics consent, Delete account) and
   `functions/` exporting `forge_functions`' `deleteAccount` and
   `guestCleanupNightly`. Add `--no-functions` for an app without accounts
   (see step 4); it leaves out `functions/` and Delete account.
2. `tools/firebase_setup.sh <name> <project-id-base>` — creates `<base>-dev`
   and `<base>-prod`. Confirm the id base first; project ids are permanent.
3. Enable what the spec needs in both projects:
   - Firestore: enable `firestore.googleapis.com` on the project (Service
     Usage API with `tools/google_token.sh`, or the console), then
     `firebase firestore:databases:create
     "(default)" --location <region> --project <id>` (ask for the region once;
     retry if the API is still propagating).
   - Auth and rules: add `"auth": {"providers": {...}}` to `firebase.json`
     (the template already wires `firestore.rules` and `functions/`), then
     `firebase deploy --only auth,firestore:rules --project <id>`. Do not use
     the Identity Platform REST API for these; it requires billing.
   - Sign in with Apple, with or without functions:
     - The App ID's capability: the template's `Runner.entitlements`
       asks for it, and the first device build registers it
       (`xcodebuild … -allowProvisioningUpdates`, `workflow/release.md`).
     - The Firebase Auth provider, by hand: the one console step of the
       scaffold, as `firebase.json` cannot enable Apple and the API that
       could needs billing. The owner opens Authentication › Sign-in method
       › Add new provider › Apple in both projects and saves it with every
       field empty (Apple platforms only: no Services ID or key).
   - Cloud Functions, unless scaffolded with `--no-functions`: they need the
     Blaze plan, so ask the user to enable it on both projects first (a paid
     service). Set `REGION` in `functions/src/config.ts` and
     `functionsRegion` in `lib/app/functions_region.dart` next to the
     Firestore location (a test pins them equal).
     - Apple revocation needs a Sign in with Apple key: by hand, as Apple
       has no API for keys, the owner creates one (Certificates, Identifiers
       & Profiles › Keys, Sign in with Apple, primary App ID the app's) or
       adds the app to an existing one, and downloads its `.p8`. Fill
       `keyId` in `functions/src/config.ts` (`clientId` is the
       bundle id already). No Services ID: the app offers Apple on Apple platforms only.
     - Store the `.p8` as the `APPLE_SIGN_IN_KEY` secret in both projects:
       `firebase functions:secrets:set APPLE_SIGN_IN_KEY --project <id>
       --data-file <path to the .p8>` (the owner gives the path; the key
       never enters the chat or a repo), then delete the downloaded file.
     - `firebase deploy --only functions --project <id>`. Until then Delete
       account reports that deleting is not available.
4. If the spec has no accounts, scaffold with `--no-functions`, then remove
   everything that hangs on a signed-in user:
   - `pubspec.yaml`: `forge_auth`, `forge_account`, `forge_support` and
     `forge_device` (the feedback form writes under `users/{uid}` and needs
     the current user).
   - `bootstrap.dart`: `AuthModule`, `DeviceModule`, `AppAccountModule` and
     `FeedbackModule`; `lib/features/account/`, `lib/features/feedback/`
     and their tests in `test/`.
   - `app.dart`: the `AuthCubit` and `ConsentCubit` providers. `router.dart`:
     the splash and auth routes, the redirect, and the Settings and
     feedback routes with their rows (Settings keeps only what the spec
     asks for). Home's sign-out button.
   - `firestore.rules`: the `users/{uid}` and feedback rules and their
     expected-results tables, back to deny-all.
   - `ios/Runner/Runner.entitlements` and the `CODE_SIGN_ENTITLEMENTS`
     lines in `ios/Runner.xcodeproj/project.pbxproj`.

   Consent is then the app's own: it keeps the answer on the device and
   uses one fixed key in place of a uid: `telemetry.restore(<key>)` and
   `telemetry.follow(<key>)` at start, and `telemetry.apply(<key>, answer)`
   whenever the user answers. The `collectUnanswered` constant moves into
   `bootstrap.dart`.

   Either way Analytics and Crashlytics collect nothing until the app
   applies an answer through the `Telemetry` that `initFirebase` returns,
   which `bootstrap.dart` registers. `AppAccountModule.collectUnanswered`
   picks opt-in (false, the template's) or opt-out (true) for a user who
   never answered, as the spec says; it goes to both `initFirebase` and
   forge_account.
5. `flutter run` on the iOS simulator, and with `--macos` on `-d macos`.
   The Mac app's first build registers its App ID and this Mac and makes
   the development profile: from `macos/`, after one `flutter build macos
   --config-only`, run `xcodebuild -workspace Runner.xcworkspace -scheme
   Runner -configuration Debug -destination platform=macOS
   -allowProvisioningUpdates` with the App Store Connect key
   (`-authenticationKeyPath`, `-authenticationKeyID`,
   `-authenticationKeyIssuerID`, as `tools/ios_upload.sh` passes them), as
   Xcode has no account on this machine. Then
   confirm sign-up (email and Apple), sending feedback
   and, once functions are deployed, deleting an account work end to end.
   Commit, push, tick nothing yet.

## Feature loop

This loop is for code features. A feature whose notes in `SPEC.md` define
their own procedure (content batches, for example) follows that procedure.

Take the first unticked feature in `SPEC.md`, plus every later unticked one
that is independent of it and of the others, and run this loop for each in
parallel. Merge each as soon as its review and CI pass; the user approves
at feature-group demos, not per PR.

Keep the slots full: the moment a feature's implementer finishes, start the
next independent unticked feature in the freed slot, without waiting for the
other tracks or for the finished one's review and merge. When the next features in order all depend
on unmerged work, pull forward any later feature that is independent (pure
calculators, tooling, a package) rather than leaving a slot idle; leave a slot
empty only when nothing independent is left, and say so. For each feature:

1. **Architect** — write a short brief: entities, repository interface, use
   cases, cubit states, screens, Firestore paths and rules. Ask the user only
   if the brief needs a decision the spec does not cover.
2. **Implementer** — on branch `feat/<feature>`: domain → data → presentation
   → module → route → security rules → tests. Run format, analyze, test.
3. **Reviewer** — review the diff: layer boundaries, failure handling, rules
   that match the data model, tests that would catch a real regression, no
   dead or speculative code. Implementer fixes; repeat until clean. Only
   code features get a Reviewer: content batches, docs and small fixes of
   one or two files rest on their own checks and CI.
4. Run the app on the simulator and exercise the feature, including the
   failure and empty states.
5. Tick the feature in `SPEC.md` and bring its Now block and Open list up
   to date in the same branch, open the PR with auto-merge on and move to
   the next feature without waiting for CI. A red CI comes back to this
   slot first.

After each feature group, show the user a short demo; the next group starts
without waiting, and the user's corrections go to the front of the queue. Record scope changes in `SPEC.md` first, then build them.

A bug that survives two fix attempts goes back to the Architect.

## Changing a Forge package

Edit, run `tools/check.sh <package>`, PR to this repo, then
tag `vX.Y.Z` on main and write the tag's GitHub release notes (`gh release
edit vX.Y.Z --notes`): what changed, and under "Upgrade" every change an app
must make, with its steps. An upgrade reads the notes of every tag it
passes (`gh release view`); upgrade steps live nowhere else. Apps pin the tag's commit and upgrade deliberately by
changing the `ref` of every forge package, in the app and its `widgetbook/`,
to the new tag's commit (`git rev-list -n1 vX.Y.Z`). While a package and an
app are developed together, point the app and its `widgetbook/` at the local
copy with a gitignored `pubspec_overrides.yaml` (`dependency_overrides` with
a `path` to `packages/<name>`); merge and tag the package before the app PR
that needs it. When several app features change Forge at once they share that
pin: test them from one integration branch and land them as one app PR.

Cloud Functions shared by apps live in `forge_functions`, an npm package
(TypeScript) that each app's `functions/` configures and exports. Every `v*`
tag's release carries it as `forge_functions-X.Y.Z.tgz`; apps depend on that
asset's URL in `functions/package.json`. An upgrade is a new URL and `npm
install`. Developed together, the app points at `file:` the local package
(built first) with `install-links=true` in `functions/.npmrc`, so one copy
of `firebase-admin` and `firebase-functions` is loaded. That pin is in the
committed `package.json` and lock: before the app PR, set the tag's asset
URL again and run `npm install` to regenerate the lock.
