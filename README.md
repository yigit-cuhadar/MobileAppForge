<p align="center">
  <img src="docs/readme/banner.webp" alt="MobileAppForge: one system that takes an app from an idea to the App Store" width="100%">
</p>

<p align="center">
  <a href="https://github.com/yigit-cuhadar/MobileAppForge/actions/workflows/ci.yml"><img src="https://github.com/yigit-cuhadar/MobileAppForge/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="https://github.com/yigit-cuhadar/MobileAppForge/releases"><img src="https://img.shields.io/github/v/tag/yigit-cuhadar/MobileAppForge?label=release&color=F2A65A" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT license"></a>
  <img src="https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter" alt="Flutter 3.50">
</p>

# MobileAppForge

I build mobile apps as products: I decide what the app is, and AI coding
agents write, test, review and ship it. MobileAppForge is the system that
makes that repeatable: a workflow from idea to store, the shared packages
every app starts with, an app template and the release scripts.

## Built with it

<table>
  <tr>
    <td width="50%" valign="top">
      <a href="https://github.com/yigit-cuhadar/get_workout"><img src="https://raw.githubusercontent.com/yigit-cuhadar/get_workout/main/store/screenshots/en/feature_graphic.png" alt="GetWorkout" width="100%"></a>
      <h3><a href="https://github.com/yigit-cuhadar/get_workout">GetWorkout</a></h3>
      A gym app with a program that fits your week, 419 exercises animated
      on a 3D body and progress you can see.<br><br>
      <b>Live on the <a href="https://apps.apple.com/app/id6836913044">App Store</a></b> · Google Play in closed testing · 33 languages
    </td>
    <td width="50%" valign="top">
      <a href="https://github.com/yigit-cuhadar/good_night"><img src="https://raw.githubusercontent.com/yigit-cuhadar/good_night/main/docs/readme/banner.webp" alt="GoodNight" width="100%"></a>
      <h3><a href="https://github.com/yigit-cuhadar/good_night">GoodNight</a></h3>
      A sleep tracker that measures your night with the phone on the bed
      and explains it in the morning, with a smart alarm and sleep sounds.<br><br>
      <b>In development</b> · a full night tracked on a real iPhone
    </td>
  </tr>
</table>

## From idea to store

```mermaid
flowchart LR
  D["<b>Discovery</b><br>questions, decisions,<br>an approved SPEC.md"]
  S["<b>Direction</b><br>scaffold, then a look<br>the owner picks"]
  B["<b>Build</b><br>one feature per pull request,<br>its screens drawn first"]
  R["<b>Release</b><br>TestFlight, App Store,<br>Google Play by script"]
  D --> S --> B --> R
```

Each phase has its file in [`workflow/`](workflow), written so any agent in
any tool can run it.

- **The owner decides, the agents build.** Anything costly or hard to
  reverse (scope, data model, paid services, publishing) comes to me as a
  question with options. The agents decide the rest and write it down.
- **`SPEC.md` is the app's memory.** Decisions, what is open and what is next
  live in the app's repo beside notes per feature area, so work resumes from the files,
  never from a chat history.
- **Roles, not one big prompt.** An architect plans and briefs,
  implementers build one feature each in their own git worktree, a reviewer
  reads every diff against the rules, a tester checks on the simulator.
- **Everything through pull requests.** CI formats, analyzes and tests each
  one, checks that the docs still match the repo, and merges it when green.
- **Stores by script.** Builds, TestFlight, Google Play uploads and store
  listings go through [`tools/`](tools); I do only what the stores' websites
  alone offer.

## Try it live

| | |
|---|---|
| **[Widgetbook](https://yigit-cuhadar.github.io/MobileAppForge/widgetbook/)** | The `forge_ui` components, running in your browser. |
| **[Design studio](https://yigit-cuhadar.github.io/MobileAppForge/studio/)** | The page the shared components were first designed on, kept as an archive (in Turkish). |
| **[API reference](https://yigit-cuhadar.github.io/MobileAppForge/)** | Every package's public API. |

## The packages

30 packages, each with its own tests. Whatever is not specific to one app's
product is built here from the start, so the next app gets it for free.

| Area | Packages |
|---|---|
| **Foundation** | `forge_core` (results, use cases, DI) · `forge_ui` (theme engine and widgets) · `forge_firebase` (bootstrap, consent-driven telemetry, Firestore access) · `forge_analytics` (screen views, sign-up and login) · `forge_device` |
| **Accounts** | `forge_auth` (email, Google, Apple, guests) · `forge_account` (consent, account deletion) · `forge_support` (feedback and its inbox) |
| **Money and growth** | `forge_purchases` (subscriptions through RevenueCat) · `forge_review` · `forge_app_gate` (forced updates, maintenance) · `forge_remote_config` |
| **Notifications** | `forge_notifications` (local) · `forge_messaging` (push, device registry) · `forge_live_activity` (iOS Live Activities from Dart) |
| **Health and sleep** | `forge_health` (Apple Health, Health Connect) · `forge_night_capture` (an overnight microphone and motion session) · `forge_sleep` (stages, metrics and score, pure Dart) · `forge_alarm` · `forge_soundscape` · `forge_sun` |
| **3D and media** | `forge_model_viewer` (a CPU-rendered viewer for 3D models) · `forge_motion` (exercise animations on a skinned body, pure Dart) · `forge_camera` · `forge_haptics` |
| **Delivery** | `forge_remote_assets` (files downloaded on demand, verified, kept offline) · `forge_remote_model` (an ML model released without an app update) · `forge_sound_training` (Python: trains and exports the sound classifier) |
| **Backend and admin** | `forge_functions` (shared Cloud Functions, TypeScript) · `forge_admin` (a Flutter-web admin panel) |

Clean Architecture in every package (domain, data, presentation), Bloc and
Cubit state, unit and widget tests. `packages/forge_auth` is the reference
implementation.

## What's in the repo

| Path | Purpose |
|---|---|
| `workflow/` | One file per phase: discovery, build, design, release. |
| `packages/` | The shared `forge_*` packages. |
| `template/` | The overlay `tools/new_app.sh` lays over `flutter create`: sign-in, Settings, feedback, account deletion and a Cloud Functions skeleton. |
| `tools/` | Scripts: new app, Firebase setup, iOS and Android uploads, secrets, checks. |
| `design/` | The canvases looks are picked on, and the archived design studio of the shared components. |
| `widgetbook/` | The Widgetbook of the `forge_ui` components. |
| `.claude/agents/` | The implementer, reviewer, tester and scaffolder agents. |
| `AGENTS.md` | The rules every agent works by. |

## License

[MIT](LICENSE). The apps built with it are separate repositories with their
own terms.

---

Yiğit Çuhadar · [LinkedIn](https://www.linkedin.com/in/yigitcuhadar/) · [GitHub](https://github.com/yigit-cuhadar)
