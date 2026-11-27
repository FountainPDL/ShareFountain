# Changelog

## 0.2.0

First working transfer capability (Android, local Wi-Fi / hotspot).

Added
- `sf_net` package: UDP broadcast discovery, TCP transfer protocol, sender and receiver
- Send, Receive, Nearby and Transfers screens are now functional
- Receiver approval dialog, SHA-256 verification per file, pause / resume / cancel / retry
- Duplicate files are kept (`name (1).ext`), never overwritten
- Path-traversal protection for every incoming path
- Device name and receive-folder settings (persisted)
- Persistent Android signing (stable key, rising versionCode) so updates install over earlier builds

Not included (yet)
- Encryption, authentication/pairing, QR, folders, background transfer, byte-level resume,
  file manager, app sharing, iOS build

## 0.1.0

Phase 0 foundation: app shell, capability registry, `sf_core`, CI/CD, Termux scripts.
