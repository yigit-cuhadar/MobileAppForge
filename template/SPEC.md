# {{APP_NAME}}

The app's state today. Any agent, in any tool, resumes from here: read Now
and Open, then only what they point to. How each feature behaves is in
`spec/`, one file per area. No history here: git has it.

## Now
<!-- Up to 15 lines: where the app stands; the next three things to do; what waits on the owner; what waits outside. -->

## Product
<!-- Purpose, audience, the core loop in 2-3 sentences. -->

## Decisions
<!-- App-wide only, one line each with its reason: platforms, auth methods, monetization, languages, offline, Cloud Functions (yes/no + why). -->
<!-- The template starts with: email sign-in, Sign in with Apple on iOS only (Android would need a Services ID); Settings with Help & feedback and analytics consent (opt-in). Keep, change or drop each line here. -->
<!-- functions:start -->
<!-- And with Cloud Functions (Blaze plan): Delete account through the deleteAccount callable; guests unused 90 days deleted nightly. -->
<!-- functions:end -->

## Features
<!-- Ordered. Tick when merged to main. Open ones: name — screens — acceptance in one line. A finished group shrinks to one line. -->
- [ ] 

## Open
<!-- Every open item exactly once, one to three lines: what is left, and the `spec/` file it belongs to. Delete it when done. -->

### An agent can do now

### Waits on the owner

### Waits outside

## Operations
<!-- Run, check and deploy commands per target; the names of the secrets and where each lives; local prerequisites. Methods are in the forge's workflow/release.md. -->

## Design
<!-- The rules neither the code nor a drawing shows. Each batch's picks go in design/decisions.md (workflow/design.md). -->
