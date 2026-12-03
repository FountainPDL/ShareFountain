# Security

## Transfers

- Every connection uses a fresh X25519 key exchange; keys for each direction
  come from HKDF-SHA256 and every record is sealed with ChaCha20-Poly1305.
  The record counter is the nonce, so altered, replayed, dropped or reordered
  records fail authentication.
- The key exchange itself is anonymous, so new devices are authenticated by
  the **security code**: both phones derive the same six digits. If someone
  sits in the middle, each phone gets a different code. The receiver sees the
  code in the approval dialog; the sender sees it on the transfer card.
  **Compare them before accepting.**
- **Trusted devices:** every device has a permanent Ed25519 identity. During
  the handshake each side signs the exchange (both ephemeral keys plus its
  role) with that identity. A proof copied from another connection fails, so
  a known identity cannot be impersonated by a man-in-the-middle. Once you
  trust a device (after comparing the code once) it is recognised by its
  identity fingerprint and the comparison is skipped. Auto-accept for trusted
  devices is optional and off by default.
- The receiver approves every transfer. Remote paths go through `safeJoin`;
  files are written to a partial area and moved into place only when SHA-256
  matches; completion is only reported after verification.
- Plain-text and older-version clients are rejected.
- Nothing is placed in the destination until every file verified; resumed
  bytes are re-checked against the sender's file with a hash before reuse.

## Limits

- Partially received data (kept for resume, up to three days) is stored
  unencrypted in the app's receive folder, like finished files.
- The identity private key (a 32-byte seed) is stored in the app's private
  preferences, not in hardware-backed storage. Someone with access to the
  unlocked phone's app data could copy it. Removing a trusted device only
  forgets it on this phone.
- Discovery announcements (device name, port) are broadcast in the clear on
  the local network.
- The cryptography is the pure-Dart `cryptography` package; it has not been
  independently audited for this app and speed on phones is unmeasured.
- Phone-to-phone only on the local network; nothing leaves your network.

## Signing

Android APKs are signed with the persistent key created by
`scripts/signing-share-fountain.sh create` (see docs/build-and-release.md).
Never commit keystores (the `.gitignore` blocks them). Without the key the
APK is named `...-debugkey.apk`.

The dependency audit workflow is informational (outdated packages), **not** a
vulnerability scanner.
