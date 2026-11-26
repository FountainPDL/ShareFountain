# Platforms

| Platform | CI build | Artifact | Notes |
| --- | --- | --- | --- |
| Android | Yes | Universal debug + release APK (debug-key signed) | No AAB yet (needs a real signing key) |
| Web | Yes | ZIP of static build | Transfer portal not implemented |
| Windows | Yes | ZIP of release folder | Not code-signed, no installer |
| Linux | Yes | tar.gz bundle | No AppImage/DEB yet |
| macOS | Yes | Unsigned ZIP | Not notarized; Gatekeeper warns |
| iOS | No | — | Needs Apple signing; planned |

Apple platforms and app-data migration are limited by OS rules; see
[app-migration.md](app-migration.md).
