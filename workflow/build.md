# Build

## Scaffold (once per app)

1. `tools/new_app.sh <name> <org> --team=<id> --github`, the Apple team
   from `LOCAL.md` — confirm the repo name with the user first; it creates
   a private GitHub repo. The app starts with email and, on iOS, Sign in with
   Apple (Android would need a Services ID), Settings (Help & feedback,
   analytics consent, Delete account) and `functions/` exporting
   `forge_functions`' `deleteAccount` and `guestCleanupNightly`.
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
   - Sign in with Apple:
     - The App ID's capability: the template's `Runner.entitlements`
       asks for it, and the first device build registers it
       (`xcodebuild … -allowProvisioningUpdates`, `workflow/release.md`).
     - The Firebase Auth provider, by hand: the one console step of the
       scaffold, as `firebase.json` cannot enable Apple and the API that
       could needs billing. The owner opens Authentication › Sign-in method
       › Add new provider › Apple in both projects and saves it with every
       field empty (Apple platforms only: no Services ID or key).
   - Cloud Functions: they need the Blaze plan, so ask the user to enable it
     on both projects first (a paid service). Set `REGION` in
     `functions/src/config.ts` and `functionsRegion` in
     `lib/app/functions_region.dart` next to the Firestore location (a test
     pins them equal).
     - Apple revocation needs a Sign in with Apple key: by hand, as Apple
       has no API for keys, the owner creates one (Certificates, Identifiers
       & Profiles › Keys, Sign in with Apple, primary App ID the app's) or
       adds the app to an existing one, and downloads its `.p8`. Fill
       `keyId` in `functions/src/config.ts` (`clientId` is the bundle id
       already).
     - Store the `.p8` as the `APPLE_SIGN_IN_KEY` secret in both projects:
       `firebase functions:secrets:set APPLE_SIGN_IN_KEY --project <id>
       --data-file <path to the .p8>` (the owner gives the path; the key
       never enters the chat or a repo), then delete the downloaded file.
     - `firebase deploy --only functions --project <id>`. Until then Delete
       account reports that deleting is not available.
4. Analytics and Crashlytics collect nothing until the app applies an answer
   through the `Telemetry` that `initFirebase` returns, which
   `bootstrap.dart` registers. `AppAccountModule.collectUnanswered` picks
   opt-in (false, the template's) or opt-out (true) for a user who never
   answered, as the spec says; it goes to both `initFirebase` and
   forge_account.
5. The Tester does the first run, `flutter run` on the iOS simulator, and
   confirms sign-up (email and Apple), sending feedback and, once functions
   are deployed, deleting an account work end to end. A defect goes to the
   Implementer. Then the Scaffolder makes the account of the screen walk
   (Screens in CI, below) with `tools/screens_account.sh apps/<name>`,
   commits and pushes; tick nothing yet.
6. The app's direction (colours, type, mood) is drawn and picked before the
   first feature: `workflow/design.md` › Order.

## Feature loop

This loop is for code features. A feature whose notes define
their own procedure (content batches, for example) follows that procedure.

Run it in parallel for the first unticked feature in `SPEC.md` and every
later one independent of it and of the others, up to the limit in
`AGENTS.md` › Machine limits. The moment an implementer finishes, start the
next independent feature, without waiting for a review or a merge. When the
next ones in order all depend on unmerged work, pull a later independent one
forward (pure calculators, tooling, a package); leave a slot empty only when
there is none, and say so. The user approves at feature-group demos, not per
PR. For each feature:

1. **Architect** — write a short brief: entities, repository interface, use
   cases, cubit states, screens, Firestore paths and rules. Ask the user only
   if the brief needs a decision the spec does not cover.
2. **Drawing** — every new screen is drawn and picked before it is built
   (`workflow/design.md`). Draw a feature group's screens together and ahead
   of the build, so that no slot waits for a pick; what has no screen starts
   meanwhile.
3. **Implementer** — on branch `feat/<feature>`: domain → data → presentation
   as picked → module → route → security rules → tests; where the app has a
   screen walk, the new screens into its `_screens`; the feature ticked in
   `SPEC.md`. Open the PR and bring CI to green (`AGENTS.md` › Git), with
   auto-merge off when a review follows and on when none does.
4. **Reviewer** — review the diff: layer boundaries, failure handling, rules
   that match the data model, tests that would catch a real regression, no
   dead or speculative code. Implementer fixes; repeat until clean. Only
   code features get a Reviewer: content batches, docs and small fixes of
   one or two files rest on their own checks and CI.
5. A feature whose risk is on the device (a permission, a native plugin,
   notifications, background work) goes to the **Tester** now, failure and
   empty states included. A defect goes back to the Implementer, then the
   Tester checks again. Every other feature waits for its group's device
   check.
6. The Architect turns auto-merge on.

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

An app may have a screen walk, `integration_test/screens_test.dart` (the
template has one): it signs in on the `-dev` project and opens each route its
`_screens` map lists. The Screens workflow runs it on an iOS simulator of a
macOS runner for every PR that touches the app, its iOS project or the walk,
and keeps a screenshot per screen as the run's `screens` artifact.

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

## Changing a Forge package

Open a PR to this repo. Its description says what changed and, under
"## Upgrade", every change an app must make, with its steps. Once it merges,
the Release workflow tags the next version with that description as its
notes; nobody tags by hand. CI checks the package and all that depend on it
(`tools/check.sh`), with two gaps to close on this Mac by running
`tools/check.sh <package>`: `forge_sound_training`, whose export tests run
only on a Mac, and `forge_alarm` or `forge_night_capture` after a change
under its `ios/`, whose Swift tests are a check that is not required. So
watch a package PR's checks without `--required`.

An app upgrades deliberately: `tools/pin_forge.sh <app dir>` moves every
forge package and the app's `functions/` to the latest release and prints
the notes of each one it passes, whose Upgrade parts are then the app's to
do. A change the app does not need waits for the next upgrade: no PR only to
move the pin.

While a package and an app are developed together, point the app at the
local copy with a gitignored `pubspec_overrides.yaml`
(`dependency_overrides` with a `path` to `packages/<name>`); merge the
package and let it be released before the app PR that needs it. When several
app features change Forge at once they share that pin: test them from one
integration branch and land them as one app PR.

Cloud Functions shared by apps live in `forge_functions`, an npm package
(TypeScript) that each app's `functions/` configures and exports. Every
release carries it as `forge_functions-X.Y.Z.tgz`; apps depend on that
asset's URL in `functions/package.json`. Developed together, the app points
at `file:` the local package (built first) with `install-links=true` in
`functions/.npmrc`, so one copy of `firebase-admin` and `firebase-functions`
is loaded. That pin is in the committed `package.json` and lock: before the
app PR, run `tools/pin_forge.sh` to set the release's URL again.
