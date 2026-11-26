# Security

Current state: no network code, so only local-logic protections exist.

Implemented in `sf_core`: file-name sanitising (separators, control characters,
Windows reserved names, length), path-traversal-safe joins, verification gate.

Planned: authenticated, encrypted sessions; PIN/QR pairing; session expiry;
package safety checks; secure temp-file cleanup.

Signing: Android release signing through GitHub Actions secrets is **not wired
yet**. Android release APKs from CI are signed with the Android debug key and
are labelled `-debugkey`. Never commit keystores (the `.gitignore` blocks them).

Dependency audit workflow is informational (outdated packages), **not** a
vulnerability scanner.
