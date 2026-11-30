# {{APP_NAME}}

Built with MobileAppForge. Work from the forge root (this repo is cloned at
`apps/{{APP_NAME}}` inside it) and follow the forge's `AGENTS.md`.

- State of the app and what to do next: `SPEC.md`.
- Starts with Settings (from Home): Help & feedback (`forge_support`), the
  analytics consent switch and Delete account (`forge_account`).
  `firestore.rules` allows only those writes; a feature widens them.
- Cloud Functions (if `functions/` exists): `forge_functions`' `deleteAccount` and
  `guestCleanupNightly`, configured in `functions/src/config.ts`. Check:
  `cd functions && npm test`. Deploy: `firebase deploy --only functions --project <id>`.
- Run: `flutter run` (debug and profile use the dev Firebase project, release uses prod)
- Check before every commit: `dart format lib test && flutter analyze && flutter test`
- Widgetbook of the app's components: `cd widgetbook && dart run build_runner build -d && flutter run -d chrome`
