# Proposal: Fleet test claims stay atomic when mkdir is not

**Created:** 2026-12-28
**Status:** ✅ Approved

## Problem

The fleet suite fails now and then in CI (run 52297726687, PR #151, which changes no fleet code):

- `FAIL: AC6 two concurrent dispatches of one change: the work-item claim lets exactly one through`
- `FAIL: AC6 one assignee, two changes, concurrent codex: exactly one wins (from empty and from a finished Job)`

The product is not at fault. The fake cluster in `plugins/specclaw-fleet/tests/lib/dispatch-env.sh`
(the `specclaw-azdo-issue` and `kubectl` stubs) uses `mkdir <dir> || <already exists>` as an atomic
test-and-set. It is not atomic on the CI runner. That job runs on image `ubuntu-26.04`, and its
`mkdir` is uutils coreutils 0.10.0, not GNU.

Evidence, from Ubuntu 26.04 (WSL, same coreutils):

- Two processes run `mkdir <same new dir>` at once, 300 times: uutils `mkdir` reports success to
  **both** 24 times. GNU `gnumkdir` does it 0 times. The `mkdir(2)` syscall called from perl does it
  0 times.
- The `specclaw-azdo-issue claim` stub on its own: both claims succeed 13 times in 300.
- Only the three `race()` calls of `ac6_codex_serial.sh`: 4 of 40 runs failed. Two were
  `race claude 049-x r1=0 r2=0`. In those, both dispatches of one change were claimed and two Jobs
  were applied. The other two were `race r1=0 r2=0` (two changes, codex), and there both Job creates
  succeeded.

The `kubectl` stub has one more step that is not atomic. `delete --raw` checks the UID and then runs
`rm -rf`. A Job that a concurrent dispatch creates between those two steps would be deleted.

The real backends are atomic. The real claim uses Azure DevOps' rev-checked tag update, and the
real Kubernetes API server applies create and precondition-delete as single operations. So the
harness reports a double win that cannot happen.

## Proposed Solution

Serialize the fake API. Both stubs (`specclaw-azdo-issue` and `kubectl` in `stub_cluster`) take one
exclusive lock before they do any work. The kernel releases the lock when the stub exits. This gives
one request at a time, as a real API server applies each object operation atomically. Then every
multi-step stub operation is atomic, whatever `mkdir` does: claim, create (directory plus uid plus
status), precondition-delete (check plus remove), and read.

The lock is `flock(2)` on a lock file the stub opens as fd 9, taken through `python3` (already
required by the fleet CI job). macOS has no `flock(1)`. This is the documented `flock 9` idiom: the
lock belongs to the open file, which the stub keeps until it exits.

No product code changes. No assertion, timeout or sleep changes.

## Scope

### In Scope
- `plugins/specclaw-fleet/tests/lib/dispatch-env.sh`: the lock in both stubs.
- A harness self-test (a new fleet case) that runs concurrent fake claims and creates, and fails if
  the stubs ever let two through.
- Plugin version bump to 0.9.26 (after #153's 0.9.25).

### Out of Scope
- Product `mkdir` locks with the same assumption: `plugins/specclaw/bin/specclaw-change-lock` and
  `plugins/specclaw/bin/specclaw-browser-lock`. They are a real product bug on Ubuntu 26.04 hosts,
  but they are a separate change. Recorded in follow-ups.
- Other suites' stubs. None of them race.

## Impact

- **Size:** bounded (spike / bounded / architectural)
- **Files affected:** 2 test files + 15 version files (estimated)
- **Complexity:** small (small / medium / large)
- **Risk:** low (low / medium / high)

## Open Questions

None.

---

**To proceed:** Review this proposal and approve to begin planning.
