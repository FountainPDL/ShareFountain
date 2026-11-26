# App sharing and migration

Not implemented yet (Phase 4). Principles:

- Export only what Android lets a normal app read (base APK and splits of
  installed apps); show what is unavailable and why.
- Never present a ZIP as an installer; never claim installability without
  validation; keep hashes and a manifest.
- App private data is not accessible to normal apps. Only app-provided
  exports and user-accessible backup mechanisms are supported.
- iOS cannot list or export installed apps.
