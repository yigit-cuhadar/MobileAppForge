# Data model

Firestore collections: path, fields, who can read and write. Other areas get
their own file here: behaviour and traps the code does not make obvious.

- `users/{uid}`: `settings.analyticsConsent` (bool); owner reads and writes.
- `users/{uid}/feedback/{id}`: forge_support's message; owner creates only.
