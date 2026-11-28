# Security

## Transfers (v0.3.0)

- Every connection uses a fresh X25519 key exchange; keys for each direction
  come from HKDF-SHA256 and every record is sealed with ChaCha20-Poly1305.
  The record counter is the nonce, so altered, replayed, dropped or reordered
  records fail authentication.
- The key exchange is anonymous. **Authentication is the security code:** both
  devices derive the same six digits. If someone sits in the middle, each
  phone gets a different code. The receiver sees the code in the approval
  dialog; the sender sees it on the transfer card. **Compare them before
  accepting.** Trusted devices (skipping the comparison) are not built yet.
- The receiver approves every transfer. Remote paths go through `safeJoin`;
  files are written to a partial area and moved into place only when SHA-256
  matches; completion is only reported after verification.
- Plain-text and older-version clients are rejected.

## Limits

- No long-term device identity yet, so there is no "trusted device".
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
