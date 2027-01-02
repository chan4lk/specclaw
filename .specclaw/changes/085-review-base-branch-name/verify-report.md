# Verification Report: 085-review-base-branch-name

**Verified:** 2027-01-02
**Model:** Opus 5.5
**Verdict:** PASS

## Acceptance Criteria

- ✅ **AC-1:** with no `git.base_branch` and `origin/HEAD -> origin/batch/2026-12-30-all`, `base_ref` gives `origin/batch/2026-12-30-all` and `specclaw-review run` exits 0. On main a206ecb it raised `base branch '2026-12-30-all' not found`, from `review_core.py:221` `head.rsplit("/", 1)[-1]` (red log: `reports/T1.md` history, rows in `run-drift-tests.sh`).
- ✅ **AC-2:** `origin/HEAD -> origin/release/main`, with `origin/main` present, gives `origin/release/main`. On main it gave `origin/main`.
- ✅ **AC-3:** `git.base_branch` of `batch/...`, `origin/batch/...`, `refs/heads/batch/...` and `refs/remotes/origin/batch/...` each gives `origin/batch/2026-12-30-all`, and `origin/` wins over a local branch.
- ✅ **AC-4:** `tests/fixtures/base-branch.tsv` drives the bash (`base_config_branch`), TypeScript (`baseBranchFrom`) and Python (`parse_block` + `branch_name`) readers. All rows pass.
- ✅ **AC-5:** six mutations, M1 (strip at the last slash) and M2 (strip any first segment) in each of py, sh and ts, are all caught.
- ✅ **AC-6:** `specclaw-file-length .` exit 0. Size: 109 of 400. Every plugin and marketplace version is 0.9.38. main is at 0.9.36, and 0.9.37 is held by change 079.
- ✅ **AC-7** (owner ruling 2027-01-02, the root fix of round 1 R1 "no version bump", which only reviewers enforced): `plugins/specclaw/tests/version-above-base.sh` runs in CI next to the version-sync step, with `BASE_REF: ${{ github.base_ref }}` and `fetch-depth: 0`.
  - When `plugins/` changed since the merge-base, the version must be strictly above the merge-base's.
  - The base is `origin/$BASE_REF` when it is set, through `base_branch_name`; a missing one is rc 2, never main. Otherwise it is `base_merge_base`.
  - A malformed version is rc 2, naming the value.
  - 15 rows (`run-version-above-base-tests.sh`). Red first, three times, and three mutations are each caught (`reports/T3.md`).
  - On the real repo, the check fails at 612412e (0.9.36 is not above 0.9.36) and passes at HEAD (0.9.38 is above 0.9.36).

## Test Results

- WSL Ubuntu LF clone `~/s085` (`C:/Users/Public/s085/`), origin/main a206ecb:
  - T1 at 612412e: drift 25/25, size-cap 86/0, base.spec.ts 18/0. 6 of 6 mutations were caught.
  - T3 rows:
    - red with no check (0/8);
    - green at eda4709 (8/8);
    - `>=` mutation caught (same-version row).
  - B3 (round 3):
    - red at 55a1dd2 (the 2 malformed-version rows fail);
    - green at 51d2dd1;
    - except-exits-1 mutation caught.
  - B1 (round 4):
    - red at 13071be (the BASE_REF batch/x and missing-ref rows fail; the three unset rows, pinning config > origin/HEAD > main, pass);
    - green at f8bc8dc (15/15);
    - ignore-BASE_REF mutation caught.
  - Full `run-review-tests.sh` at 256ad09: exit 0, 239 PASS, 0 FAIL, in 394 s.
  - `run-mod-tests.sh` at 256ad09: exit 0, ALL PASS (bun 35/0 and 76/0, plugin validate, plugin test with branch.test.ts).
  - At ff7a73f:
    - version rows 15/0;
    - drift 25/0;
    - the check with `BASE_REF=main` and unset: rc 0, "0.9.38 is above 0.9.36".
  - The B1 and B3 fixes touched only the two version scripts and ci.yml, so the review and mod suites were not rerun after 256ad09.
- `specclaw-verify size`: 109 production lines against origin/main @ a206ecb (cap 400). `specclaw-file-length .`: exit 0.
- Review (WSL, default `claude -p` backend):
  - Round 1: open, 0/1/0. R1: no version bump, fixed in 8697994 (0.9.38).
  - Round 2 `--since`: R1 fix not proven, because no test proved a version bump. This led to the owner ruling and AC-7.
  - Round 3 `--final`: 0/1/1. Fix proof proven (2 test files fail at 612412e and pass on HEAD). New major B3, fixed.
  - Round 4 `--final`: 0/1/3. B1, the CI step ignoring `github.base_ref`, was raised as a major and fixed by owner ruling.
  - Round 5 `--final`: clean, 0/0/4, at 31551073d6.
- Verdict: `Review: CLEAN (+ records-only commits) — 5 rounds, final pass 31551073d6, models sonnet/opus; last round 0/0/4 b/M/m`, rc 0.
- No UI, so there are no screenshots.

## Issues Found

No blocking issues. The minors, the callers left on their own base-name rule, and the review-memory miss are in `follow-ups.md`.
