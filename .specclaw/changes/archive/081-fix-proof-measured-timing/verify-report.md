# Verification Report: 081-fix-proof-measured-timing

**Verified:** 2027-01-02
**Model:** Opus 5.5
**Verdict:** PASS

## Acceptance Criteria

- ✅ **AC-1:** AC-1 rows pass: a test-only timing fix whose test passes on the pre-fix commit here (`failed`) is proven by a measured record from the merge-base (8/50 before, 50/50 after, under load, with a 50/50-red mutation) in the next `--since` round and in a final pass right after the failed round; the verdict is then clean. A `not_proven` proof is closed the same way.
- ✅ **AC-2:** AC-2 rows pass: runs 49, failures_before 0 and 51, failures_after 1, `"fifty"`, a JSON boolean, a missing count, no load, no commands, an unresolvable `failed_on`, tests that miss the proof's, a test absent at `failed_on` (round 2, B6), `failed_on` after the pre-fix commit, and a code change after `passed_on` are each rejected with `measured proof rejected: <why>`, and the major stays carried.
- ✅ **AC-3:** `review.proof_min_runs: 10` accepts 10 runs; `0` and `abc` are rejected with a reason naming the key.
- ✅ **AC-4:** `proof` refuses runs below the minimum, failures_before 0, failures_after 1, a partial flag set, `--mutation` alone and a test absent at `--failed-on` (exit 2, no `proof.jsonl` line); a good measured record is written and summarised.
- ✅ **AC-5:** the existing fix-proof rows pass unchanged; an ordinary record never overrides `failed`.
- ✅ **AC-6:** one mutation per AC, plus the review-round checks: M1–M9 each caught (exit 1), see `reports/T1.md`.
- ✅ **AC-7:** `review_core.py` 1286 → 1232 lines, baseline lowered; `specclaw-file-length .` exit 0; size cap 312 of 400; all 14 `plugin.json` and 7 marketplace entries read 0.9.30 (0.9.29 is reserved for 079; origin/main is at 0.9.28).
- ✅ **AC-8:** (round 3, B1, coordinator decision) a test that changed between `failed_on` and `passed_on` with no mutation, an empty mutation and a mutation red on 49 of 50 runs are rejected by the gate and refused by `proof`; a test identical at both commits needs no mutation.

## Test Results

- WSL Ubuntu LF clone (`C:/Users/Public/s081/run.sh plugins/specclaw-review/tests/run-review-tests.sh`):
  - Round-2 fix: red exit 1 (4 failures), green exit 0 (227 PASS).
  - Round-3 fix: red exit 1 (11 failures), green exit 0 (233 PASS).
  - Mutations (`C:/Users/Public/s081/mut.sh`): M1–M9 all exit 1.
- `python3 plugins/specclaw/bin/specclaw-file-length .`: exit 0 (140 checked, 28 baselined, 0 stale, 0 violations).
- `bash plugins/specclaw/bin/specclaw-verify size .specclaw 081-fix-proof-measured-timing`: exit 0, 312 production lines against origin/main @ 1dbbb07063 (cap 400).
- Review (Windows Git Bash, default `claude -p` backend):
  - Round 1 `--final`: exit 3 (NOT RUN, a backend reply holding no JSON array). Round 2 in the same environment parsed a valid reply, so round 1 was transient; the review tool keeps no raw reply on exit 3 (follow-ups.md).
  - Round 2 `--final`: exit 1, major B6 fixed.
  - Round 3 `--final`: exit 1, major B1 fixed on the coordinator's decision.
  - Round 4 `--since 4b4944f0e7`: exit 1. Its fix proof was not proven because the suite timed out in Git Bash, so the WSL red/green run was recorded with `specclaw-review proof` (exit 0). R1 ("no version bump") was a false positive of the delta round: c263435 bumped every manifest.
  - Round 5 `--final`: exit 0, clean 0/0/2, fix proof proven by the recorded run, at 0001583046.
  - `specclaw-review verdict --change 081-fix-proof-measured-timing`: exit 0, `Review: CLEAN · 5 rounds, final pass 0001583046, models sonnet/opus; last round 0/0/2 b/M/m`.
- CI on the PR runs the full suite.
- No UI: no screenshots.

## Issues Found

No blocking issues. Minors in `follow-ups.md`.
