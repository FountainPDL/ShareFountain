<p align="center"><img src="app/assets/icon/share_fountain_icon.png" width="160" alt="Share Fountain"></p>

# Share Fountain

**Send · Receive · Share · More** — a universal file-transfer ecosystem built with Flutter for Android, iOS, Windows, macOS, Linux and the web.

> **Status: Phase 0 (foundation).** The app shell, capability registry, core
> engine library, CI/CD and Termux tooling exist. **File transfer, device
> discovery and app sharing are not implemented yet.** See
> [docs/roadmap.md](docs/roadmap.md) for exactly what is done and what is not.

## How this project is built

Everything is compiled, tested and packaged on **GitHub Actions**. You do not
need Flutter, Dart, the Android SDK or a PC. From a phone with Termux you
push code, trigger workflows, watch them and download artifacts.

```bash
scripts/build-share-fountain.sh tests          # run analysis + tests on GitHub
scripts/build-share-fountain.sh android --watch
scripts/monitor-share-fountain.sh --logs       # status, failed logs, artifacts
scripts/download-share-fountain.sh android     # APK -> Downloads/ShareFountain
```

Full guide: [docs/build-and-release.md](docs/build-and-release.md).

## Layout

| Path | Purpose |
| --- | --- |
| `app/` | Flutter application (UI, navigation, theming, brand config) |
| `packages/sf_core/` | Pure-Dart core: capability registry, transfer state machine, queue, hashing, safe file names, duplicate policy, engine interfaces |
| `scripts/` | Termux management scripts and CI helpers |
| `.github/workflows/` | Tests, per-platform builds, release, quality, dependency audit |
| `docs/` | Architecture, capabilities, security, roadmap, build guide |
| `web/` | Reserved for the browser portal (not implemented) |

## Honest platform notes

Features differ per platform and the app says so at runtime (Tools →
Capability registry). Examples: iOS cannot list or export installed apps; a
browser cannot listen for incoming connections; Android app installs always
need user confirmation. See [docs/platforms.md](docs/platforms.md).

## License

MIT (see [LICENSE](LICENSE)). Change it if you prefer another license.
