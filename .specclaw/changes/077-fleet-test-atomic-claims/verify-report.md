# Verification Report: 077-fleet-test-atomic-claims

**Verified:** 2026-12-29
**Model:** Opus 5.5
**Verdict:** PASS

## Acceptance Criteria

- ✅ **AC-1:** on WSL Ubuntu with `mkdir (uutils coreutils) 0.10.0`, `ac6_codex_serial.sh` passed 10 of 10 runs and its three race checks 100 of 100. Before the fix the same race checks failed 4 of 40 runs.
- ✅ **AC-2:** the stress case `ac6_fake_api_atomic.sh` passed 10 of 10 with the lock; without it, on the same uutils host, it failed 2 of 3.
- ✅ **AC-3:** M1 (`claim_change` ignores claim exit 3) caught 3 of 3 by "two concurrent dispatches of one change"; M2 (`create_job` treats AlreadyExists as success) caught 3 of 3 by "one assignee, two changes, concurrent codex: exactly one wins".
- ✅ **AC-4:** `run-fleet-tests.sh` on the uutils host: 279 PASS, 7 FAIL, none from this change. 5 came from running a `plugins/`-only copy without `.github/` (the 3 cases pass 4/4 each when rerun with it). 2 are in `ac40_push_retry.sh`, which does not use the changed stubs and fails the same way on `origin/main` on this host; GitHub CI on main passes it. GitHub CI on this PR runs the whole suite.
- ✅ **AC-5:** `marketplace.json` (7 entries) and all 14 `plugin.json` files read 0.9.26.

## Test Results

- `bash plugins/specclaw-fleet/tests/run-fleet-tests.sh` (WSL Ubuntu, uutils mkdir): exit 1; 279 PASS, 7 FAIL, all explained under AC-4 (see `reports/T1.md`).
- Raw proof outputs: after-races.out (`RESULT: 0/100 failed`), after-cases.out (`ac6_fake_api_atomic.sh: 0/10`, `ac6_codex_serial.sh: 0/10`), mutations.out (M1 3/3, M2 3/3); details in `reports/T1.md`.
- `build.test_command`, `lint_command`, `build_command`: not configured.
- shellcheck: not installed on this host (Windows or WSL); not run.
- `specclaw-preset-check .` exit 1 and `specclaw-quality-scan . --gate` exit 1: every violation is in files this change does not touch (for example `plugins/specclaw-dash/hooks/*.ts`, `plugins/specclaw/lib/budget.py`); they exist on main and are what #153 (gate baseline) addresses. The two changed test files add none.
- size cap: 42 production lines against origin/main @ 15d7cf939b (cap 400)
- No UI: no screenshots.

## Issues Found

No blocking issues. Follow-up: `specclaw-change-lock` and `specclaw-browser-lock` use the same `mkdir` lock pattern (in `follow-ups.md`).

## Summary

**Passed:** 5/5 criteria
**Failed:** 0/5 criteria
**Verdict:** PASS

**Code Review:** APPROVED_WITH_NOTES — 3 findings: 0 BLOCK, 1 WARN, 2 NOTE (the WARN asked for the task report with the AC-1 to AC-4 evidence: `reports/T1.md`)
Review: CLEAN · 2 rounds, final pass f60e84c57a, models sonnet/opus; last round 0/0/0 b/M/m
