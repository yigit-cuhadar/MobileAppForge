# MobileAppForge

A system for building many Flutter + Firebase apps. This repo holds the
workflow, shared packages and app template. Each app is its own repo, cloned
into `apps/<name>` (gitignored here).

Talk to the user in Turkish: messages, questions, question dialogs, recaps
and whatever a sub-agent or another session puts to them. Code, comments,
commits, PRs and the docs are English. No app targets Turkey: spend no work
on its law (KVKK), stores, payments, localisation or examples unless the
user names Turkey for that app.

Everything needed to continue is in the two repos and in `LOCAL.md`, never
in one tool's memory or chat history.

## Layout

| Path | Purpose |
|---|---|
| `workflow/` | One file per phase, and `design.md`. Read only what the work at hand needs. |
| `packages/` | The shared `forge_*` packages; `README.md` lists them. |
| `template/` | Overlay copied onto `flutter create` by `tools/new_app.sh`. |
| `tools/` | Scripts; each opens with its own usage. |
| `design/` | The canvases looks are picked on, here and in each app. `design/studio.html` is an archive. |
| `widgetbook/` | The catalog of the `forge_ui` components. |
| `apps/<name>/SPEC.md` | The app's state. Resume any app from here. |
| `apps/<name>/spec/` | How the app's features behave, one file per area. |
| `LOCAL.md` | Gitignored notes of this machine and these accounts: ids, devices, how credentials are reached. Read it when it exists. |

## Phases

1. **Discovery** — `workflow/discovery.md`. Ends with an approved `SPEC.md`.
2. **Build** — `workflow/build.md`. Scaffold, the app's direction, then one
   feature at a time, each new screen drawn and picked before it is built
   (`workflow/design.md`).
3. **Release** — `workflow/release.md`. Credentials, device installs,
   TestFlight, Google Play.

To resume: read Now and Open in `apps/<name>/SPEC.md`, then only what they
point to, and the workflow file of the phase.

## Working with the user

- Ask before decisions that are costly or hard to reverse: product scope, data
  model, auth methods, paid services (Blaze plan, Cloud Functions), anything
  public or irreversible (creating repos or projects, publishing, deleting
  data).
- Ask at the moment it comes up, in the tool's question dialog (without one,
  a numbered question in the chat): one question per decision, 2-4 options,
  the recommendation first. A question about a look is never asked without
  its drawing: it is picked on its canvas (`workflow/design.md`). Never leave
  a question inside a status report or a sub-agent's summary. Other work goes
  on meanwhile.
- Sub-agents never take these decisions: they stop and report the question
  with its options and a recommendation, and the main session asks.
- Decide the rest yourself. An app-wide decision goes under Decisions in
  `SPEC.md`, a trap the code does not show in the area's `spec/` file.
- Asked where things stand ("ne durumdayız?"), answer in the chat in this
  form. Per app: its name and state in one line; at most three things waiting
  on the owner, numbered by importance, each with its time; one line with
  what waits outside and how many more wait on the owner (listed only on
  "hepsi"). Last, in one line: the work running now and the open questions,
  each already asked in its dialog or on its canvas.
- Until an app's first store release its stored data is test data: no work
  goes into keeping, rescoring or converting it, and it weighs nothing in a
  recommendation. A change that invalidates it says so in the PR.
- Never ask the user to do by hand what an API or CLI can do. If a credential
  is missing, ask them to run `tools/secret.sh set <NAME>` (it prompts; the
  value never enters the chat), then do the rest yourself. Read secrets only
  as `$(tools/secret.sh get <NAME>)` inside a command; never print them. A
  store step an API can do goes into `tools/`.

## Where things are written

- `SPEC.md` is the app's state today: Now, decisions with a one-line reason,
  open work, operations. `spec/<area>.md` holds behaviour the code does not
  make obvious. Change them only when something they say stops being true or
  an item opens or closes; most PRs touch neither.
- Neither holds history, finished checks, looks, deliverables (listings,
  legal text, notification copy: files of their own) or what the code plainly
  says. A closed item is deleted. Each fact stands in one place; elsewhere a
  pointer.
- A rule for every app goes here, a phase's procedure in its workflow file,
  an app's own procedure in that app's `workflow/<topic>.md`, a fact about
  this machine or these accounts in `LOCAL.md`, never in a repo: both repos
  may be public.
- `tools/docs_check.py` lists the Markdown files a repo may hold and fails a
  PR on any other, on a dead path or section reference, and on a doc over its
  size limit. At the limit, cut what is settled; never raise it.
- Every page made for the owner is a file in the repo, committed in the same
  change. A claude.ai artifact is only a published copy: name the file, never
  the link alone.
- Comment only what the code cannot say.

## Architecture

Clean Architecture, feature-first: `lib/features/<feature>/{domain,data,presentation}`.
`packages/forge_auth` is the reference implementation.

- **domain** — entities, repository interfaces, use cases. Pure Dart; imports
  nothing from Flutter, Firebase or `data`.
- **data** — repository implementations and data sources. Data sources throw;
  repositories wrap every call in `guard(..., mapper: mapFirebaseError)` and
  return `Result<T>`. Use `FirestoreCollection<T>` for Firestore.
- **presentation** — Cubits (`Equatable` states) and widgets. Cubits call use
  cases only, never repositories. Widgets hold no business logic. A full Bloc
  only when events need transforming (debounce, restartable).
- DI: `get_it` through `sl`. Each feature has one `FeatureModule`, registered
  in `lib/app/bootstrap.dart`. Only modules and pages creating cubits touch `sl`.
- Routing: `go_router`, every route in `lib/app/router.dart`.
- UI: `forge_ui` widgets and `Gap` spacing, colors and sizes from the theme,
  never hard-coded; the app's picked look lives in its theme and components.
- No speculative options or unused parameters, in packages too.

## Shared packages

Anything another app could use (auth, a 3D viewer, purchases, health data,
notifications, generic widgets) is a package in `packages/` from the start;
only the app's own features, data model and content live in the app. When
unsure, make it a package. A package knows nothing about the app using it: no
app names, codes, strings or content, and no secrets. The app passes those in.

Changing, pinning and upgrading one: `workflow/build.md` › Changing a Forge
package.

## Tests

Unit-test use cases with logic, repositories and cubits (`mocktail`,
`bloc_test`, `fake_cloud_firestore`); packages also test their widgets'
behaviour (gestures, callbacks). An app's screens get widget tests only for
critical flows, once their look has settled, and no integration tests:
verify them in the screen walk's pictures or on the simulator.

## Git

- `gh` CLI for everything on GitHub. The forge and each app are separate
  repos under one owner.
- Never commit to `main`. One branch and PR per feature. A PR that gets no
  review is opened with auto-merge on (`gh pr merge --squash --auto
  --delete-branch`), one that does gets it when the review is clean: it then
  merges itself when CI is green. A change to the rules (`AGENTS.md`,
  `workflow/`, `.claude/agents/`) gets its own PR.
- Before every commit: `dart format`, `flutter analyze` and the test files of
  what you changed, with `--timeout 60s`; after a docs change
  `tools/docs_check.py <repo root>`. Never the full suite here: CI runs it on
  the PR. A sub-agent waits for it (`gh pr checks <n> --watch --required`, in
  the background; without `--required` when the PR's base is not `main`),
  fixes what is red and hands back when it is green.
- A push to a PR whose auto-merge is on can arrive after it merged and is
  then lost: turn it off first (`gh pr merge <n> --disable-auto`), push, see
  that the PR is open and its head is your commit, then turn it on again.
- The main checkouts, this root and `apps/<name>`, stay on `main`: pull them
  before starting, and do no work in them but a feature group's device check.
  Work happens in a git worktree, `.worktrees/<topic>` for the forge and
  `apps/<name>_<topic>` for an app (paths to the forge root keep working),
  removed with its branch once merged. One left behind is unfinished work.

## Machine limits

- Run independent work in parallel (different files, neither needs the
  other's result), each sub-agent on its own branch and worktree, at most
  four code sub-agents at once.
- One Flutter build, simulator or emulator at a time, uploads and phone
  installs included. The Tester does every device check, one after another;
  no other sub-agent builds, the Scaffolder's uploads aside.
- Checks run on iOS first; Android on the emulator after it.
- No Firebase Emulator on this machine: develop against the app's `-dev`
  project. It runs only in CI, for the security rules (`rules_test/`).
- Memory turns into swap on the same disk: kill a runaway `flutter_tester`
  first when free disk drops. After a device check or an install, and after
  an upload once its archive is checked, delete the checkout's `build/` and
  its `DerivedData/Runner-*` entry.

## Roles

A tool without sub-agents plays all roles itself, in order. A tool without
the models below gives the Architect, the Implementer and the Reviewer its
strongest model and the other two a mid-tier one.

| Role | Does | In Claude Code |
|---|---|---|
| Architect | Discovery, data model, feature breakdown, briefs, putting decisions to the owner, checking what comes back, final call. Hands code, device checks and mechanical work to the other roles. | The main session: Opus 5.6, effort the owner's |
| Implementer | One feature or fix end to end, with tests; hard bugs; drawings | `claude-opus-5-6`, high |
| Reviewer | Reviews each code feature diff against this file and the spec | `claude-opus-5-6`, high |
| Tester | Device checks and capture runs; edits no code | `claude-sonnet-5-6`, high |
| Scaffolder | Mechanical, fully specified work | `claude-sonnet-5-6`, medium |

In Claude Code `.claude/agents/` defines the roles:

- Nothing runs on Fable, and no role on a model but its row's. A definition's
  `model` is a full id, as an alias moves to a newer version by itself.
- Start a role without a per-call `model`: it overrides the definition and
  sticks when the agent is resumed. Work that fits a role never goes to a
  general-purpose agent; a built-in agent used anyway gets `opus` or
  `sonnet`.
- The Architect may raise one call's effort to `xhigh` for a hard bug, a data
  model, security rules or the review of one of those; it sticks on resume
  too. Nothing goes higher unless the owner asks.
