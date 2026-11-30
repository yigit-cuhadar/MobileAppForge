# {{APP_NAME}}

The app's state. Any agent, in any tool, resumes from here: read Now and
Open, then only the sections they point to.

## Now
<!-- 10-15 lines, kept true with every change: the date; where the app stands; the next three things to do, each pointing at its section; what waits on the owner; what waits outside. -->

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
<!-- Every open item exactly once, one to three lines, pointing at its Feature notes section. Remove when done. -->

### An agent can do now

### Waits on the owner

### Waits outside

Reference: read only what the work at hand needs.

## Operations
<!-- Run, check and deploy commands per target; the names of the secrets and where each lives; local prerequisites. Methods are in the forge's workflow/release.md. -->

## Data model
<!-- Firestore collections: path, fields, who can read/write. The template starts with:
- `users/{uid}`: `settings.analyticsConsent` (bool); owner reads and writes.
- `users/{uid}/feedback/{id}`: forge_support's message; owner creates only. -->

## Design
<!-- The studio links and the rules the studio does not show. Each batch's picks go in design/decisions.md (workflow/design.md). Never how things look. -->

## Feature notes
<!-- How each feature behaves where the code does not make it obvious, one `###` area per feature group; keep it true when the feature changes. -->
