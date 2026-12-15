# {{APP_NAME}}

Built with MobileAppForge. This repo is cloned at `apps/{{APP_NAME}}` inside the
forge; follow the forge's `AGENTS.md`.

- State of the app and what to do next: `SPEC.md`. How its features behave:
  `spec/`, one file per area.
- Signs in with email, and with Apple on iOS and macOS (the Runners'
  entitlements).
- Starts with Settings (from Home): Help & feedback (`forge_support`) and
  the analytics consent switch (`forge_account`). `firestore.rules` allows
  only their writes; a feature widens them.
<!-- functions:start -->
- Settings also has Delete account (`forge_account`), through the
  `deleteAccount` callable.
- Cloud Functions: `forge_functions`' `deleteAccount` and
  `guestCleanupNightly`, configured in `functions/src/config.ts` (the
  Apple team and key ids are placeholders until filled; the key is the
  `APPLE_SIGN_IN_KEY` secret). Check: `cd functions && npm test`. Deploy:
  `firebase deploy --only functions --project <id>`.
<!-- functions:end -->
- Run: `flutter run` (debug and profile use the dev Firebase project, release uses prod)
- Check before every commit: `dart format lib test && flutter analyze && flutter test`
- Widgetbook of the app's components: `cd widgetbook && dart run build_runner build -d && flutter run -d chrome`
