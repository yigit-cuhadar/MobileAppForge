# MobileAppForge

A system for building many Flutter + Firebase apps. This repo holds the
workflow, shared packages and app template. Each app is its own repo, cloned
into `apps/<name>` (gitignored here).

Talk to the user in Turkish: messages, questions, question dialogs, recaps
and whatever a sub-agent or another session puts to them. Code, comments,
commits, PRs and the docs are English. Turkish says nothing about an app's
market: no app targets Turkey. Spend no work on Turkey's law (KVKK),
stores, payments, localisation or examples unless the user names Turkey
for that app.

Everything needed to continue is in the two repos and in `LOCAL.md`; nothing
depends on one tool's memory or chat history. Any agent in any tool works
from this file.

## Layout

| Path | Purpose |
|---|---|
| `workflow/` | One file per phase. Read only the phase you are in. |
| `packages/` | The shared `forge_*` packages. Every app starts with `forge_core`, `forge_ui`, `forge_firebase`, `forge_auth` (email; Sign in with Apple on iOS and macOS), `forge_account` (consent, account deletion), `forge_support` (feedback) and `forge_device`, and with `functions/` on `forge_functions` (`deleteAccount`, guest cleanup) unless scaffolded with `--no-functions`. |
| `template/` | Overlay copied onto `flutter create` by `tools/new_app.sh`. |
| `tools/` | Scripts; each opens with its own usage. |
| `design/studio.html` | MobileAppForge Studio, the shared components' design. An app's is `apps/<name>/design/studio.html`. |
| `widgetbook/` | Widgetbook of the `forge_ui` components. Each app has its own in `apps/<name>/widgetbook`. |
| `apps/<name>/SPEC.md` | The app's state. Resume any app from here. |
| `apps/<name>/spec/` | How the app's features behave, one file per area. |
| `LOCAL.md` | Gitignored notes of this machine and these accounts: ids, devices, how credentials are reached here. Read it when it exists. |

## Phases

1. **Discovery** — `workflow/discovery.md`. Ends with an approved `SPEC.md`.
2. **Build** — `workflow/build.md`. Scaffold, then one feature at a time.
3. **Design** — `workflow/design.md`. After every feature is ticked; a UX pass
   first when flows need rework.
4. **Release** — `workflow/release.md`. Credentials, device installs,
   TestFlight, Google Play uploads. Store steps an API can do go into
   `tools/`; the owner does only those the stores' websites alone offer.

To resume: read Now and Open in `apps/<name>/SPEC.md`, then only what they
point to: a section, the `spec/<area>.md` of the work at hand, and the
workflow file of its phase.

## Working with the user

- Ask before decisions that are costly or hard to reverse: product scope, data
  model, auth methods, paid services (Blaze plan, Cloud Functions), anything
  public or irreversible (creating repos/projects, publishing, deleting data).
  Offer 2-4 options with a recommendation first.
- Until an app's first store release, its stored data (nights, scores,
  settings, documents) is test data. Keeping it valid weighs nothing in a
  decision or a recommendation, and no work goes into rescoring or
  converting it; a change that invalidates it says so in the PR.
- Put each such decision to the user as a question with options at the
  moment it comes up, through the tool's question dialog (in a tool without
  one, a numbered question with its options in the chat), one question per
  decision. Never leave it as a note inside a status report or a sub-agent's
  summary. Work that does not depend on the answer goes on meanwhile.
- Sub-agents never take these decisions: they stop and report each one with
  2-4 options and a recommendation, and the main session asks the user.
- Decide the rest yourself. Note an app-wide decision under Decisions in
  `SPEC.md`, a trap the code does not show in the area's `spec/` file.
- Never ask the user to do by hand what an API or CLI can do. If a credential
  is missing, ask them to run `tools/secret.sh set <NAME>` (it prompts; the
  value never enters the chat) and then do the work yourself. Read secrets
  only as `$(tools/secret.sh get <NAME>)` inside a command; never print them.

## Where things are written

- `SPEC.md` is the app's state today: Now, decisions with a one-line reason,
  open work, operations. `spec/<area>.md` holds behaviour the code does not
  make obvious. Change them only when something they say stops being true or
  an item opens or closes; most PRs touch neither.
- Neither holds history: no finished checks, build-by-build record, PR
  numbers or story of how a decision was reached (git and the PRs have
  those). A closed item is deleted, not marked done. Nor do they hold
  deliverables (store listings, legal text, mail and notification copy:
  files of their own), looks, or what the code plainly says.
- `tools/docs_check.py` fails a PR when a path or a section reference
  (`Open › Waits outside`) in the docs no longer matches the repo, or a doc
  passes its size limit. At the limit, cut what is settled; never raise it.
- Rules for every app go here; a phase's procedure goes in its workflow
  file, and an app's own procedure (content batches and the like) in that
  app's `workflow/<topic>.md`.
- A fact about this machine or these accounts goes in `LOCAL.md`, never in a
  repo: both repos may be public.
- Every page made for the owner (a canvas, a studio, any other page) is a
  file in the repo, committed in the same change. A claude.ai artifact is
  only a published copy and opens only for the Claude account that
  published it: wherever its link is written, the file's path is written
  too, never the link alone, and a session on another account publishes
  the file again and replaces the link.
- Markdown files are only these, in the forge and in every app; paths are
  from the repo's root. A new one is allowed only when none of them fits:
  add its row here in the same change (a rule change, so its own PR).
  `tools/docs_check.py` fails on any other `.md` in git.

  | Markdown file | Holds |
  |---|---|
  | `AGENTS.md`, `template/AGENTS.md` | The forge's rules; an app's commands and pointers |
  | `CLAUDE.md` | `@AGENTS.md` only, for Claude Code |
  | `README.md` | The repo's front page for people |
  | `workflow/*.md` | One procedure per phase; in an app, one of its own procedures |
  | `.claude/agents/*.md` | One sub-agent per role |
  | `SPEC.md`, `template/SPEC.md` | The app's state |
  | `spec/*.md`, `template/spec/*.md` | An app's behaviour notes and data model, one file per area |
  | `design/decisions.md` | An app's design picks (`workflow/design.md`) |
  | `LOCAL.md` | This machine and these accounts, gitignored |
  | `third_party/*`, `ios/*`, `android/*` | Copied or generated by tools, not written here |

- Comment only what the code cannot say.

## Architecture

Clean Architecture, feature-first: `lib/features/<feature>/{domain,data,presentation}`.

- **domain** — entities, repository interfaces, use cases. Pure Dart; imports
  nothing from Flutter, Firebase or `data`.
- **data** — repository implementations and data sources. Data sources throw;
  repositories wrap every call in `guard(..., mapper: mapFirebaseError)` and
  return `Result<T>`. Use `FirestoreCollection<T>` for Firestore.
- **presentation** — Cubits and widgets. Cubits call use cases only, never
  repositories. Widgets hold no business logic.
- State: `flutter_bloc` Cubits with `Equatable` states. Use a full Bloc only
  when events need transforming (debounce, restartable).
- DI: `get_it` through `sl`. Each feature has one `FeatureModule`, registered
  in `lib/app/bootstrap.dart`. Only modules and pages creating cubits touch `sl`.
- Routing: `go_router`, every route in `lib/app/router.dart`.
- UI before the design phase: `forge_ui` widgets, `Gap` spacing, theme colors
  only. No custom styling, no hard-coded colors or sizes.
- Code generation through `build_runner` is allowed: new models may use freezed and
  json_serializable; existing hand-written models stay as they are.
- Small use cases of a feature share one `<feature>_usecases.dart`.
  `packages/forge_auth` is the reference implementation of all of the above.

Keep it lean: no speculative options or unused parameters, in packages too.

## Shared packages

Anything not specific to one app's product is built as a package in
`packages/` from the start: infrastructure, generic widgets, engines and
integrations another app could use (auth, a 3D viewer, purchases, health
data, notifications). Only the app's own features, data model and content
live in the app. When unsure, make it a package. This repo is public, so
packages hold no secrets and no app content.

A package knows nothing about the app using it: no app names, no app-specific
codes or strings; the app passes those in.

Changing, tagging, pinning and upgrading a package, and `forge_functions`:
`workflow/build.md` › Changing a Forge package.

## Design

A studio page (`design/studio.html` here for the shared components,
`apps/<name>/design/studio.html` for an app) is where a new look is drawn and
picked. Once it is built, the code is the source and Widgetbook its catalog:
nobody redraws the studio to follow the code. The rules for drawing, asking,
studios and Widgetbook are in `workflow/design.md`.

## Tests

Unit-test use cases with logic, repositories and cubits (`mocktail`,
`bloc_test`, `fake_cloud_firestore`). No widget or integration tests of app
screens before the design phase but the screen walk, which opens each screen
in CI and judges nothing (`workflow/build.md` › Screens in CI); verify
screens in its screenshots and on the simulator instead.
Packages test their widgets' behaviour (gestures, callbacks) with widget tests.

## Git

- `gh` CLI for everything on GitHub. The forge and each app are separate
  repos under one owner (`gh repo view` in each names it).
- Never commit to `main`. One branch and PR per feature. Open every PR
  with auto-merge on (`gh pr merge --squash --auto --delete-branch`): it
  merges itself when CI is green, and nobody waits for it. A change to the
  rules (`AGENTS.md`, `workflow/`, `.claude/agents/`) gets its own PR; a
  change of only `SPEC.md` or other notes rides in the next PR of that repo. Commit messages: imperative, what and why.
- A push to a PR whose auto-merge is on can arrive after it merged and is
  then lost: turn it off first (`gh pr merge <n> --disable-auto`), see the
  PR still open, push, see the PR's head is your commit (`gh pr view <n>
  --json headRefOid`), then turn it on again.
- Before every commit: `dart format`, `flutter analyze`, `flutter test` in the
  package or app you touched, and after a docs change `tools/docs_check.py
  <repo root>`. CI repeats this on every PR.
- The two main checkouts, this root and `apps/<name>`, stay on `main`: pull
  them before reading or starting anything, and do no work in them but a
  feature group's device check. Work
  happens in a git worktree (`git worktree add`): `.worktrees/<topic>` for
  the forge, `apps/<name>_<topic>` for an app, so paths that reach the forge
  root keep working. It is removed with its local branch when its PR is
  merged. A worktree left behind
  is unfinished work: its branch name says what.

## Machine limits

- One simulator at a time. Device checks run on iOS; an Android check runs
  only on the emulator, after the iOS check, never beside a simulator. An
  app with a macOS target is also checked as a Mac app, never beside a
  simulator.
- No Firebase Emulator on this machine: develop against the app's `-dev`
  project. The emulator runs only in CI, where it tests the app's
  security rules (`rules_test/`).
- Run independent work in parallel, each sub-agent on its own branch, and in
  its own git worktree when two share a repo. Work is
  independent when it touches different files and neither needs the other's
  result.
- Never two Flutter builds or simulator runs at once, uploads and phone
  installs included: the Tester does every device check, one at a time; the
  other sub-agents only format, analyze and unit-test, the Scaffolder's
  uploads aside.
- When a device check is due and its scope: `workflow/build.md` › Feature
  loop.
- Where the tool has cloud sessions, the Implementer and the Reviewer run in
  them, off this machine (`workflow/build.md` › Cloud sessions).
- Memory turns into swap on the same disk: run tests with `--timeout 60s`,
  never build while an agent runs the full suite, and kill a runaway
  `flutter_tester` first when free disk drops. After a device check delete the
  checkout's `build/` and its `DerivedData/Runner-*` entry.

## Roles

The workflow is written in roles so it runs in any tool. A tool without
sub-agents plays all roles itself, in order. A tool without the models below
gives the Architect, the Implementer and the Reviewer its strongest model and
the other two a mid-tier one.

| Role | Does | In Claude Code |
|---|---|---|
| Architect | Discovery, data model, feature breakdown, briefs, putting decisions to the owner, checking what comes back, final call. Hands code, device checks and mechanical work to the other roles. | The main session: Opus 5.6, effort the owner's |
| Implementer | One feature or fix end to end, with tests; hard bugs; drawings | `claude-opus-5-6`, high |
| Reviewer | Reviews each code feature diff against this file and the spec | `claude-opus-5-6`, high |
| Tester | Device checks and capture runs; edits no code | `claude-sonnet-5-6`, high |
| Scaffolder | Mechanical, fully specified work | `claude-sonnet-5-6`, medium |

In Claude Code (2.1.354 or later) `.claude/agents/` defines the roles:

- Nothing runs on Fable, and no role on a model but its row's. A definition's
  `model` is a full id: an alias moves to a newer version by itself, and one
  of the main session's family runs on the main session's version.
- Start a role without a per-call `model`: it overrides the definition and
  sticks when the agent is resumed. So work that fits a role never goes to a
  general-purpose agent; a built-in agent used anyway gets `opus` or
  `sonnet`.
- The Architect may raise one call's effort to `xhigh` for a hard bug, a data
  model, security rules or the review of one of those; it sticks on resume
  too. Nothing goes higher unless the owner asks.
