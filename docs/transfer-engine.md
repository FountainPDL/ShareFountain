# Transfer engine

## Implemented (Phase 0, in `sf_core`, unit-tested in CI)

- State machine with the 12 required states and validated transitions
- Retry counting for failed/interrupted sessions
- Verification gate: completion requires `finishVerification(matches: true)`
- Priority queue
- SHA-256 hashing
- Duplicate-handling decisions and unique naming
- File-name sanitising and path-traversal-safe joins

## Not implemented yet (Phase 2)

Networking, chunking, adaptive chunk size, pause/resume over the wire,
bandwidth control, persisted recovery state, encryption, discovery adapters.
Interfaces for these exist in `engine_interfaces.dart` but have no
implementation.
