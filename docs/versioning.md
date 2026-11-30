# Versioning

One version, one command.

```bash
# 1. Add a "## X.Y.Z" section at the top of CHANGELOG.md
# 2. Sync every instance:
scripts/bump-version.sh X.Y.Z
```

Every instance of the version (all must agree; CI fails otherwise):

| Where | Notes |
| --- | --- |
| `app/pubspec.yaml` | `X.Y.Z+1`; CI replaces `+N` with the commit count (Android versionCode) |
| `packages/sf_core/pubspec.yaml` | same version as the app |
| `packages/sf_net/pubspec.yaml` | same version as the app |
| `app/lib/config/app_version.dart` | `appVersion`, the only source for UI text |
| `CHANGELOG.md` | first `## X.Y.Z` heading |
| `README.md` | `Status: vX.Y.Z` line |
| `docs/roadmap.md` | `Current version: X.Y.Z` line |

Checks: `scripts/ci/check-version.sh` (first step of the Tests workflow) and
`app/test/version_test.dart`. The UI (Home, Settings) reads `appVersion`, so
no version text is hard-coded in screens. Build artifacts take the version from
`app/pubspec.yaml` (APK versionName/versionCode, BUILD-INFO, release names).
The Release workflow refuses a version that differs from the pubspec.
