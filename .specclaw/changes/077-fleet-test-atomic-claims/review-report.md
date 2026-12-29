# Code Review Report: 077-fleet-test-atomic-claims

**Reviewed:** 2026-12-29
**Model:** Sonnet 5.5
**Verdict:** APPROVED_WITH_NOTES

## Summary

3 findings: 0 BLOCK, 1 WARN, 2 NOTE

design.md absent, skipping D8. Scope (D9): only the two files in T1 plus the 15 manifests in T2; no product code, no `.specclaw` code, no assertion loosened, no sleep/retry/timeout added.

## Findings

### [WARN] plugins/specclaw-fleet/tests/cases/ac6_fake_api_atomic.sh:1 — Test quality
**Problem:** AC-2 (the stress case fails without the lock on a uutils `mkdir` host) and AC-1/AC-3/AC-4 are not evidenced in the diff; tasks.md says the mutations are run by hand and the T1 box is still `[ ]` (T2 is `[x]`). The Windows run here was too slow to finish (120 s), so the case was not confirmed passing in this review.
**Fix:** Record the task report: the lock-removed failure on Ubuntu 26.04, the two AC-3 mutations, and the passing full suite, before merge.

### [NOTE] plugins/specclaw-fleet/tests/lib/dispatch-env.sh:26 — Correctness (verified, no defect)
**Problem:** None. The line `exec 9>>"$CALLS.lock" && python3 -c "import fcntl; fcntl.flock(9, fcntl.LOCK_EX)" || exit 1` holds up:
- flock attaches to the open file description. python3 inherits fd 9, blocks on the lock, then exits; bash's own fd 9 keeps the same description, so the lock stays held until the stub (and any child still holding fd 9) exits. Both stubs open their own description on the same file, so they exclude each other (flock conflicts between separate opens, even in one process).
- Fail closed: a failed `exec` redirection or a missing python3 or fcntl both reach `|| exit 1` before any state is touched. The stub's first line (the `$CALLS` append) runs before the lock, but it touches only the call log.
- No deadlock: `kubectl create -f -` reads stdin only after the lock is taken, and the here-string or pipe producer calls no stub. Neither stub calls the other or itself (they use only jq, grep, sed and coreutils). The `$CALLS.lock` file survives `reset_env` (`: > "$CALLS"` does not touch it); that is harmless.
- Portable to bash 3.2: only `exec N>>`, `&&`/`||`, `local` and single-quoted concatenation; python3 `fcntl` ships on macOS.
**Suggestion:** None.

### [NOTE] plugins/specclaw-fleet/tests/cases/ac6_fake_api_atomic.sh:21 — Naming / one-liner
**Problem:** `pair()` backgrounds its commands with `> /dev/null 2>&1`, so a stub failure from `exit 1` on a lock error is indistinguishable from a legitimate loser (exit 1 from AlreadyExists). It then counts as a "loser", so a broken lock (for example python3 missing) gives 0 winners and fails the check. That is the correct direction, so no change is needed. Separately, the version jumps 0.9.22 to 0.9.26 per AC-5 as specified; confirm the skipped numbers are intentional.
**Suggestion:** None required.

## Verdict Rationale

The change is confined to the test harness and a version bump. The flock-on-fd-9 design serializes both stubs for their whole lifetime, fails closed, avoids stdin deadlock, and uses no flock(1) or GNU-only features. No product code, assertion, sleep, retry or timeout changed. The only open item is that the verification evidence (AC-1..AC-4) must be recorded, since it is not visible in the diff.
