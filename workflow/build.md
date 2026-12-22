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
   - `integration_test/`, `test_driver/` and
     `.github/workflows/screens.yml`: the screen walk signs in.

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
5. The Tester does the first run: `flutter run` on the iOS simulator, and
   with `--macos` on `-d macos`.
   The Mac app's first build registers its App ID and this Mac and makes
   the development profile: from `macos/`, after one `flutter build macos
   --config-only`, run `xcodebuild -workspace Runner.xcworkspace -scheme
   Runner -configuration Debug -destination platform=macOS
   -allowProvisioningUpdates` with the App Store Connect key
   (`-authenticationKeyPath`, `-authenticationKeyID`,
   `-authenticationKeyIssuerID`, as `tools/ios_upload.sh` passes them)
   when Xcode has no account signed in. Then
   confirm sign-up (email and Apple), sending feedback
   and, once functions are deployed, deleting an account work end to end.
   A defect goes to the Implementer. Then the Scaffolder makes the account
   of the screen walk (Screens in CI, below) with
   `tools/screens_account.sh apps/<name>`, commits and pushes; tick nothing
   yet.

## Feature loop

This loop is for code features. A feature whose notes define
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
   → module → route → security rules → tests, and the feature's screens
   into the walk's `_screens`. Run format, analyze, test.
3. **Reviewer** — review the diff: layer boundaries, failure handling, rules
   that match the data model, tests that would catch a real regression, no
   dead or speculative code. Implementer fixes; repeat until clean. Only
   code features get a Reviewer: content batches, docs and small fixes of
   one or two files rest on their own checks and CI.
4. A feature whose risk is on the device (a permission, a native plugin,
   notifications, background work) goes to the **Tester** now, failure and
   empty states included. A defect goes back to the Implementer, then the
   Tester checks again. Every other feature waits for its group's device
   check; until then its PR's Screens run shows its screens.
5. The Implementer ticks the feature in `SPEC.md` in the same branch and
   opens the PR with auto-merge on. The slot moves to the next feature
   without waiting for CI; a red CI comes back to it first.

After each feature group the Tester pulls the app's `main`, builds it
once in that checkout and exercises every feature of the group on the
simulator, failure and empty states included; what it finds goes to the
front of the queue as fixes, each briefed by the Architect to an Implementer.
Then the Architect shows the user a short demo. The next group starts without
waiting for either, and the user's corrections go to the front of the queue.
Record scope changes in `SPEC.md` first, then build them.

A bug that survives two fix attempts goes back to the Architect for a new
brief.

## Screens in CI

Every app has a screen walk, `integration_test/screens_test.dart`: it signs
in on the `-dev` project and opens each route its `_screens` map lists. The
Screens workflow runs it on an iOS simulator of a macOS runner for every PR
that touches the app, its iOS project or the walk, and keeps a screenshot
per screen as the run's `screens` artifact.

- Looking at a PR's screens is `gh run download <run id> -n screens`, not a
  build on the owner's machine. The walk fails when the app does not build
  or cannot sign in; it judges no look.
- It is not a required check and a PR does not wait for it: a run takes
  about twenty minutes, and macOS runners are not always free.
- `tools/screens_account.sh apps/<name>` makes the account, once per app;
  its password lives only in the repo's `SCREENS_PASSWORD` secret. An app
  that gates its screens (onboarding, a profile) puts the account past them
  with a tool of its own, named in the walk.
- It shows only what Flutter draws, with that account's data and plan.
  System dialogs, permissions, native screens, purchases and anything timed
  stay for the device check.

## Cloud sessions

Where the tool has cloud sessions, the Implementer and the Reviewer each run
in one, off the owner's machine: steps 2 and 3 of the feature loop, and a
package change. The Architect stays the main session and starts them. A tool
without cloud sessions runs both roles as sub-agents here.

- The environment is made once by the owner (Claude Code: at claude.ai/code;
  its name is in `LOCAL.md`): limited network access with package managers
  allowed, and the setup script `curl -fsSL
  https://raw.githubusercontent.com/yigit-cuhadar/MobileAppForge/main/tools/cloud_setup.sh
  | bash`, which installs the Flutter version CI pins.
- A session clones one repo from GitHub, so push the base it starts from
  first. It has no `LOCAL.md`, no secret, no simulator and none of this
  machine's files: its brief carries everything else it needs and names its
  role, whose instructions are in `.claude/agents/`. The session itself is
  started on that role's model and effort. An app's `AGENTS.md` leads it to
  the forge's rules.
- The Implementer's session ticks the feature in `SPEC.md`, pushes
  `feat/<feature>` and opens the PR without auto-merge. The Reviewer's
  session reviews that PR and writes its findings as one comment on it; the
  Implementer's session gets them as a follow-up and fixes. When the review
  is clean and step 4, where it applies, has passed, the Architect turns
  auto-merge on.
- A decision is still the owner's: the session stops and reports it, and the
  Architect asks.
- These stay on this machine: the Tester with every device check, whatever
  needs a secret or the `-dev` project (deploys, seeding, store work), and a
  package developed together with an app through `pubspec_overrides.yaml`.

## Changing a Forge package

Edit, run `tools/check.sh <package>` and open a PR to this repo. Its
description says what changed and, under "## Upgrade", every change an app
must make, with its steps. Once it merges, the Release workflow tags the next
version with that description as its notes; nobody tags by hand.

An app upgrades deliberately: `tools/pin_forge.sh <app dir>` moves every
forge package, the app's `widgetbook/` and its `functions/` to the latest
release and prints the notes of each one it passes, whose Upgrade parts are
then the app's to do. A change the app does not need waits for the next
upgrade: no PR only to move the pin. While a package and an
app are developed together, point the app and its `widgetbook/` at the local
copy with a gitignored `pubspec_overrides.yaml` (`dependency_overrides` with
a `path` to `packages/<name>`); merge the package and let it be released before the
app PR that needs it. When several app features change Forge at once they share that
pin: test them from one integration branch and land them as one app PR.

Cloud Functions shared by apps live in `forge_functions`, an npm package
(TypeScript) that each app's `functions/` configures and exports. Every
release carries it as `forge_functions-X.Y.Z.tgz`; apps depend on that
asset's URL in `functions/package.json`. Developed together, the app points at `file:` the local package
(built first) with `install-links=true` in `functions/.npmrc`, so one copy
of `firebase-admin` and `firebase-functions` is loaded. That pin is in the
committed `package.json` and lock: before the app PR, run
`tools/pin_forge.sh` to set the release's URL again.
