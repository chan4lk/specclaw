# Follow-ups

Deferred by the review loop: minors and pre-existing findings.

- [minor B12] `plugins/specclaw/bin/specclaw-browser-lock:253` `claim_guard` blocks in flock(2) with no timeout, in `cmd_acquire` and in `cmd_release` (in change-lock too). The header promises that a wedged pool can never hang the build (NFR3), but a stalled guard holder now hangs every acquire and release, and the acquire timeout cannot fire. Use a non-blocking flock (LOCK_EX|LOCK_NB) in a short retry loop bounded by the deadline, or wrap the perl call in a timeout. (round 1) <!-- fp:e05468b5de67 class:other -->
- [minor B4] `plugins/specclaw/bin/specclaw-change-lock:138` `claim_guard` is copied verbatim into specclaw-change-lock and specclaw-browser-lock, and the perl start-gate one-liner is copied into both test suites. A fix to one copy (a timeout, or Windows handling) can miss the other. Share one helper that both scripts source, or add a test that fails if the copies differ. (round 1) <!-- fp:0f731b5ad86b class:other -->
