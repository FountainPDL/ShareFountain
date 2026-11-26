# Roadmap and status ledger

Legend: Done = written and committed. **Verified** only means CI ran green;
nothing here has been verified until you see a green run.

## Phase 0 — Foundation (this package)

| Item | Status |
| --- | --- |
| Repository structure, docs, license, templates | Written |
| `sf_core` library + unit tests | Written, **not yet run** |
| Flutter app shell, brand config, themes, capability viewer + widget tests | Written, **not yet run** |
| GitHub Actions: tests, 5 platform builds, release, quality, audit, auto-format | Written, **not yet run** |
| Termux scripts (setup, update, build, monitor, download, release) | Written, ShellCheck clean, not run on a device |
| Icon pipeline (flutter_launcher_icons on the runner) | Written, not yet run |

## Next phases (all not started)

1. Phase 1 — Settings persistence, device identity, permissions framework
2. Phase 2 — Transfer engine: local TCP, discovery, chunking, resume, encryption, verification, real Send/Receive UI
3. Phase 3 — File manager, previews, QR
4. Phase 4 — Installed apps, APK/split export with manifests
5. Phase 5 — Web portal
6. Later — iOS builds, signing, groups, cloud, migration, business/education modes
