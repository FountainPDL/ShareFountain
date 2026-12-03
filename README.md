<p align="center"><img src="app/assets/icon/share_fountain_icon.png" width="160" alt="Share Fountain"></p>

# Share Fountain

**Send · Receive · Share · More** — a universal file-transfer ecosystem built with Flutter for Android, iOS, Windows, macOS, Linux and the web.

> **Status: v0.5.1.** Send and receive files and whole folders between devices
> on the same Wi-Fi or hotspot (Android build). Transfers are encrypted,
> approved by the receiver and verified with SHA-256. If the connection drops
> they reconnect and continue where they stopped. New devices are checked with
> a security code; devices you trust are recognised by a cryptographic
> identity. **Not yet:** background transfer, QR pairing, file manager, app
> sharing, iOS. See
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

**One-time, before your first APK:** `scripts/signing-share-fountain.sh create`
(creates the permanent signing key so every update installs over the last one).

Full guide: [docs/build-and-release.md](docs/build-and-release.md).

## Layout

| Path | Purpose |
| --- | --- |
| `app/` | Flutter application (UI, navigation, theming, brand config) |
| `packages/sf_core/` | Pure-Dart core: capability registry, transfer state machine, queue, hashing, safe file names, duplicate policy |
| `packages/sf_net/` | Discovery + TCP transfer protocol, sender and receiver (dart:io, tested on loopback in CI) |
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
