# MobileAppForge

A system for building many **Flutter + Firebase** apps with **AI coding agents**. This repo holds the workflow, the shared packages and the app template; each app lives in its own repo.

## What's inside
| Path | Purpose |
|---|---|
| `workflow/` | One file per phase: discovery → build → design → release. |
| `packages/` | The shared `forge_*` packages (below). |
| `template/` | Overlay applied on `flutter create` by `tools/new_app.sh`: email and Apple sign-in, Settings (feedback, analytics consent, account deletion) and a Cloud Functions skeleton. |
| `tools/` | Scripts: new app, Firebase setup, iOS / Android / Google Play uploads, secrets, the admin claim, checks. |
| `design/studio.html` | Design studio of the shared components. |
| `widgetbook/` | Widgetbook of the `forge_ui` components. |
| `.claude/agents/` | Scaffolder, implementer and reviewer agents. |

## Shared packages
`forge_core` (DI, env) · `forge_device` (app and device details) · `forge_ui` · `forge_firebase` · `forge_auth` (email, Google, account linking, email verification) · `forge_account` (account deletion, analytics consent, sync status) · `forge_purchases` · `forge_notifications` · `forge_messaging` (push, device registry) · `forge_support` (feedback, support inbox) · `forge_remote_config` · `forge_app_gate` (forced update / maintenance) · `forge_review` · `forge_health` (steps, workouts, sleep sessions with stages, the night's vitals) · `forge_sleep` (sleep stages, metrics, score and smart wake from a night log) · `forge_alarm` (one alarm the app rings itself, rising tone and notification, iOS and Android) · `forge_soundscape` (layered sleep sounds and a sleep timer) · `forge_haptics` (haptic taps and custom patterns) · `forge_night_capture` (an overnight microphone and motion session that writes a night log) · `forge_remote_model` (a model file released through Storage and Remote Config, verified and kept on the device) · `forge_remote_assets` (files a Storage catalog names, downloaded on demand, verified and kept on the device for offline use) · `forge_sound_training` (Python: trains a sound classifier for `forge_night_capture` from a training store, exports Core ML and TFLite, compares it with the live model on a gold set, and a local gold-set labelling page) · `forge_sun` (sunrise, sunset and the moon's phase from an approximate location or the time zone) · `forge_camera` · `forge_model_viewer` (3D) · `forge_motion` · `forge_live_activity` · `forge_admin` (Flutter-web admin panel: access gate, menu shell, dashboard, announcements, users, support inbox, app settings) · `forge_functions` (shared Cloud Functions, TypeScript)

Clean architecture per package (data / domain / presentation), Bloc/Cubit state, unit and widget tests.

## How agents work here
- Every app has a `SPEC.md`: decisions, data model, feature notes and a "Now" block, so any agent in any tool can resume without chat history.
- Costly or irreversible decisions go to the human as a question with options; agents decide the rest and record it in `SPEC.md`.
- CI checks the packages, scaffolds the template, and builds the Widgetbook on every push.

---
Yiğit Çuhadar · [LinkedIn](https://www.linkedin.com/in/yigitcuhadar/) · [GitHub](https://github.com/yigit-cuhadar)
