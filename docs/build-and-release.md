# Build and release (phone-only workflow)

Nothing is compiled on your phone. Termux only runs Git, `gh` and scripts.

## One-time setup in Termux

```bash
pkg install git gh unzip
termux-setup-storage        # allow access so downloads can go to Downloads
gh auth login               # then: gh auth setup-git
git config --global user.name "Your Name"
git config --global user.email "you@example.com"
```

## Everyday commands

```bash
scripts/update-share-fountain.sh status
scripts/update-share-fountain.sh apply-zip ~/storage/downloads/update.zip --commit "msg" --push
scripts/build-share-fountain.sh tests --watch
scripts/build-share-fountain.sh android --watch
scripts/build-share-fountain.sh all
scripts/monitor-share-fountain.sh --logs
scripts/download-share-fountain.sh android
```

## Workflows

| Workflow | Trigger | What it does |
| --- | --- | --- |
| Tests | push to main, PRs, manual | analyze + tests for `sf_core` and the app |
| Build Android/Web/Windows/Linux/macOS | manual | build, package, checksums, upload artifact |
| Build All | manual | tests, then selected platform builds |
| Release | manual (`release-share-fountain.sh`) | tests, all builds, GitHub Release (draft + pre-release by default) |
| Code Quality | push, PRs | shell syntax + ShellCheck; formatting check (informational) |
| Auto Format | manual | runs `dart format` on the runner and commits |
| Dependency Audit | weekly, manual | lists outdated packages |

Artifacts: `Share-Fountain-Android` (debug + `release-debugkey` APKs),
`-Web`, `-Windows`, `-Linux`, `-macOS`, each with `BUILD-INFO-*.txt` and
`SHA256SUMS-*.txt`.

## First-run note

The Flutter SDK is not pinned (stable channel). Platform folders and icons
are generated on the runner. If a first run fails, run
`scripts/monitor-share-fountain.sh --logs` and send the output.
