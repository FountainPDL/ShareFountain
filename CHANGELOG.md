# Changelog

## 0.5.1

Fixed
- A failed transfer (for example a checksum mismatch) left an empty resume folder
  in the receive folder for up to three days; it is now removed immediately
  unless it holds bytes worth resuming
- Tests: the tamper test assumed a tampered transfer can never complete, which
  stopped being true once auto-reconnect and resume existed. It now checks the
  real guarantee: tampered bytes are never saved, kept partial data is an exact
  prefix of the real file, and any file that does complete is byte-identical

## 0.5.0

Resume, reconnect and folders.

Added
- Byte-level resume: after a dropped connection the transfer continues from the
  bytes the receiver already holds. The sender proves (SHA-256 of the prefix)
  that its file still starts with those bytes; if the file changed, that file
  restarts from the beginning
- Automatic reconnect: up to 3 attempts after a drop, no new approval needed
  for a transfer you already accepted. When attempts run out the transfer is
  "Interrupted" and Retry continues it
- Folder sending: pick a whole folder, structure is preserved (links are never
  followed). Android asks for "All files access" to read folders
- All-or-nothing receiving: files are only moved into place after EVERY file
  verified, so a failed transfer never leaves a half-received folder
- A transfer that already finished is not delivered twice if the sender
  reconnects (the receiver answers "done")
- Partial data is scoped to the sender's proven identity and deleted after
  three days if abandoned
- Tests: resume sends only the remainder, auto-reconnect, changed file
  restarts, all-or-nothing, no duplicates, identity-scoped partials, stale
  cleanup, folder listing (nesting, empty folders, links, limits)

Changed
- Wire protocol v4. v0.4.x and v0.5.0 cannot talk to each other: update both phones
- Incoming interrupted transfers are cleared by "Clear finished"

Fixed
- A reconnect while the receiver still held the old connection could have two
  handlers writing the same partial file; a new connection now takes over and
  the old one finishes cleanup first

Still not included
- QR pairing, background transfer (the app must stay open), file manager,
  app sharing, iOS build. Received partial data is not encrypted at rest

## 0.4.1

Fixed
- Settings trusted-devices widget test failed with "Too many elements": it scrolled
  without naming the page's list while the page has several scrollables. Test-only
  fix; no change to app behaviour


## 0.4.0

Trusted devices.

Added
- Permanent Ed25519 device identity (created on first run). Both devices prove
  their identity during the handshake by signing the exchange, so a proof
  copied from another connection is rejected
- Trusted devices: verify a new device once (compare the code, tick "Trust this
  device"), and from then on it is recognised and no code comparison is needed
- Settings: list and remove trusted devices, show this device's ID, optional
  "accept from trusted devices automatically" (off by default)
- Device ID (fingerprint) shown on approval dialogs and transfer cards
- Version tooling: `scripts/bump-version.sh` updates every instance of the
  version; `scripts/ci/check-version.sh` and `version_test.dart` fail CI if any differ

Changed
- Wire protocol v3 (adds the identity exchange). v0.3.x and v0.4.0 cannot talk
  to each other: update both phones
- `sf_core` and `sf_net` now share the app version

Fixed
- CHANGELOG.md was accidentally emptied by the 0.3.0 update script; history restored
- README and docs no longer carry stale version numbers; UI version text comes from one constant

Still not included
- QR pairing, folders, background transfer, byte-level resume, file manager,
  app sharing, iOS build. The identity key is stored in the app's private
  preferences, not in hardware-backed storage


## 0.3.0

Encrypted transfers.

Added
- Encrypted channel: X25519 key exchange (fresh keys per connection, forward secrecy),
  ChaCha20-Poly1305 for every record, per-direction counters (no replay/reorder)
- Six-digit security code shown on both devices; compare it before accepting
  to detect a man-in-the-middle
- Tests: tampered handshake / offer / file data is detected, nothing readable
  (names, content, device name) crosses the network, wrong magic and bad keys dropped
- Devices on the old unencrypted protocol are no longer listed or accepted

Changed
- Wire protocol v2 (v0.2.x and v0.3.0 cannot talk to each other; update both phones)
- Replaced the hanging plaintext frame test

Fixed (v0.3.1 patch)
- Socket `done` futures are observed so writes to a closed connection no longer
  surface as unhandled errors; the tamper-test relay tolerates hang-ups
- CI prints full test error text

Still not included
- Trusted devices (the code must be compared each time), QR pairing, folders,
  background transfer, byte-level resume, file manager, app sharing, iOS build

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

Not included
- Encryption, authentication/pairing, QR, folders, background transfer, byte-level resume,
  file manager, app sharing, iOS build

## 0.1.0

Phase 0 foundation: app shell, capability registry, `sf_core`, CI/CD, Termux scripts.
