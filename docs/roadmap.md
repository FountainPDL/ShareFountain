# Roadmap and status ledger

Current version: 0.4.0

Legend: **Verified** means a CI run was green. Written-but-not-run code is
labelled as such.

## Phase 0 - Foundation (v0.1.0)

Verified green on GitHub Actions (tests + builds).

## Trusted devices (v0.4.0)

| Item | Status |
| --- | --- |
| Ed25519 identity, signed handshake transcript, trust store, auto-accept option | Written, **not yet compiled or run** (syntax-checked only) |
| Tests: replayed/wrong-role/malformed/tampered proofs, trust recognition, trust UI | Written, **not yet run** |
| Version tooling (`bump-version.sh`, `check-version.sh`, `version_test.dart`) | Tested locally with shell; Dart test **not yet run** |

## Encryption (v0.3.0)

| Item | Status |
| --- | --- |
| `SecureChannel` (X25519 + HKDF + ChaCha20-Poly1305), security code | Written, **not yet compiled or run** (syntax-checked only) |
| Tests: handshake, tamper detection, wire secrecy, bad input | Written, **not yet run** |
| Approval dialog + transfer cards show the code | Written, **not yet run** |
| Transfer speed with pure-Dart crypto on phones | **Unmeasured** |

## Phase 1+2 - Local transfer (v0.2.0)

| Item | Status |
| --- | --- |
| `sf_net`: framing, discovery, receiver, sender | Written. Syntax-checked locally; **not yet compiled or run** |
| Loopback integration tests (multi-file, folders, empty file, duplicates, decline, retry, cancel, traversal, bad checksum, garbage input) | Written, **not yet run** |
| Send / Receive / Nearby / Transfers / Settings UI | Written, **not yet run** |
| Persistent signing + rising versionCode | Script and workflow written; signing step **not yet run** on a real APK |
| Real two-phone transfer | **Not tested on devices** |

## Known limits

- Encrypted since v0.3.0. New devices need a security-code comparison; trusted devices (v0.4.0) skip it.
- App must stay open; no background service. Screen-off may interrupt.
- Retry restarts from zero (no byte-level resume).
- Files only (no folder picking yet), picked files are copied to the app cache by Android's picker.
- Discovery uses UDP broadcast (assumes /24 networks); some Wi-Fi and hotspots block it, so manual IP entry is provided.
- Saving to Downloads needs the user to grant "All files access".

## Next

1. QR pairing (needs a camera plugin; deliberately deferred to limit package conflicts)
2. Foreground service for background transfers, byte-level resume
3. Folder sending, file manager, previews
4. Installed apps / APK export
5. Web portal
6. iOS builds, desktop polish
