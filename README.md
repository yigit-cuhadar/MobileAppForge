# MobileAppForge

A system for building many **Flutter + Firebase** apps with **AI coding agents**. This repo holds the workflow, the shared packages and the app template; each app lives in its own repo.

## What's inside
| Path | Purpose |
|---|---|
| `workflow/` | One file per phase: discovery → build → design → release. |
| `packages/` | The shared `forge_*` packages (below). |
| `template/` | Overlay applied on `flutter create` by `tools/new_app.sh`: email and Apple sign-in, Settings (feedback, analytics consent, account deletion) and a Cloud Functions skeleton. |
| `tools/` | Scripts: new app, Firebase setup, iOS / Android / Google Play uploads, secrets, checks. |
| `design/studio.html` | Design studio of the shared components. |
| `widgetbook/` | Widgetbook of the `forge_ui` components. |
| `.claude/agents/` | Scaffolder, implementer and reviewer agents. |

## Shared packages
`forge_core` (DI, env) · `forge_device` (app and device details) · `forge_ui` · `forge_firebase` · `forge_auth` (email, Google, account linking, email verification) · `forge_account` (account deletion, analytics consent, sync status) · `forge_purchases` · `forge_notifications` · `forge_messaging` (push, device registry) · `forge_support` (feedback, support inbox) · `forge_remote_config` · `forge_app_gate` (forced update / maintenance) · `forge_review` · `forge_health` · `forge_camera` · `forge_model_viewer` (3D) · `forge_model_store` (large on-device AI model downloads) · `forge_motion` · `forge_live_activity` · `forge_agent` (tool-using agent: approval, MCP tools) · `forge_llm` (on-device language models) · `forge_rag` (questions over the user's own documents, with cited sources) · `forge_admin` (Flutter-web admin panel: access gate, menu shell, announcements, users) · `forge_functions` (shared Cloud Functions, TypeScript)

Clean architecture per package (data / domain / presentation), Bloc/Cubit state, unit and widget tests.

## How agents work here
- Every app has a `SPEC.md`: decisions, data model, feature notes and a "Now" block, so any agent in any tool can resume without chat history.
- Costly or irreversible decisions go to the human as a question with options; agents decide the rest and record it in `SPEC.md`.
- CI checks the packages, scaffolds the template, and builds the Widgetbook on every push.

---
Yiğit Çuhadar · [LinkedIn](https://www.linkedin.com/in/yigitcuhadar/) · [GitHub](https://github.com/yigit-cuhadar)
