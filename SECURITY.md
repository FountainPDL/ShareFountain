# Security Policy

Share Fountain is in early development (Phase 0). No network transfer code
exists yet, so the attack surface is currently small.

## Reporting a vulnerability

Please open a private security advisory on GitHub
(Security → Advisories → Report a vulnerability) rather than a public issue.

## Rules for contributors

- Never commit secrets, keystores or signing keys.
- Treat every remote file name and path as hostile (use `sanitizeFileName` and
  `safeJoin` from `sf_core`).
- Never report a transfer as verified before hash verification succeeds.
- Do not claim a package is installable unless it was validated.

See [docs/security.md](docs/security.md).
