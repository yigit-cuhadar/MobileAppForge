# Build

## Scaffold (once per app)

1. `tools/new_app.sh <name> <org> --github` — confirm the repo name with the
   user first; it creates a private GitHub repo. The app starts with
   email and, on iOS, Sign in with Apple (Android would need a Services
   ID), Settings (Help & feedback, analytics consent, Delete account) and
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
     - The Firebase Auth provider: `firebase.json` cannot enable Apple.
       With a token from `tools/google_token.sh`, `POST
       https://identitytoolkit.googleapis.com/admin/v2/projects/<id>/defaultSupportedIdpConfigs?idpId=apple.com`
       with `{"enabled": true}` (iOS only: no Services ID or key). Not yet
       tried here; if the project refuses it, the owner enables Apple by
       hand in the console (Authentication › Sign-in method › Apple, no
       fields), and this step is updated with what worked.
   - Cloud Functions, unless scaffolded with `--no-functions`: they need the
     Blaze plan, so ask the user to enable it on both projects first (a paid
     service). Set `REGION` in `functions/src/config.ts` and
     `functionsRegion` in `lib/app/functions_region.dart` next to the
     Firestore location (a test pins them equal).
     - Apple revocation needs a Sign in with Apple key: by hand, as Apple
       has no API for keys, the owner creates one (Certificates, Identifiers
       & Profiles › Keys, Sign in with Apple, primary App ID the app's) or
       adds the app to an existing one, and downloads its `.p8`. Fill
       `teamId` and `keyId` in `functions/src/config.ts` (`clientId` is the
       bundle id already). No Services ID: the app offers Apple on iOS only.
     - Store the `.p8` as the `APPLE_SIGN_IN_KEY` secret in both projects:
       `firebase functions:secrets:set APPLE_SIGN_IN_KEY --project <id>
       --data-file <path to the .p8>` (the owner gives the path; the key
       never enters the chat or a repo), then delete the downloaded file.
     - `firebase deploy --only functions --project <id>`. Until then Delete
       account reports that deleting is not available.
4. If the spec has no accounts, scaffold with `--no-functions` and remove
   `forge_auth` and `forge_account` from `pubspec.yaml`, `bootstrap.dart`,
   `app.dart`, `router.dart` and Settings, and `Runner.entitlements` with
   its `CODE_SIGN_ENTITLEMENTS`; the app then applies the consent answer
   itself. Either way Analytics and Crashlytics
   collect nothing until the app applies an answer through the `Telemetry`
   that `initFirebase` returns (keyed by user id, or one fixed key without
   accounts). `AppAccountModule.collectUnanswered` picks opt-in (false, the
   template's) or opt-out (true) for a user who never answered, as the spec
   says; it goes to both `initFirebase` and forge_account.
5. `flutter run` on the iOS simulator; confirm sign-up (email and Apple), sending feedback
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
   dead or speculative code. Implementer fixes; repeat until clean.
4. Run the app on the simulator and exercise the feature, including the
   failure and empty states.
5. Tick the feature in `SPEC.md` and bring its Now block and Open list up
   to date in the same branch, open the PR with auto-merge on and move to
   the next feature without waiting for CI. A red CI comes back to this
   slot first.

After each feature group, show the user a short demo and get approval before
the next group. Record scope changes in `SPEC.md` first, then build them.

A bug that survives two fix attempts goes back to the Architect.
