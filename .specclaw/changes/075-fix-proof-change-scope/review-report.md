**Verdict:** APPROVED

# Code Review Report: 075-fix-proof-change-scope

**Reviewed:** 2026-12-28
**Model:** claude-sonnet-5-5

design.md absent, skipping D8. Findings already in review/round-*.json and follow-ups.md (including the mb_base..base docs clause) are not repeated.

## Summary

3 findings: 0 BLOCK, 1 WARN, 2 NOTE

## Findings

### [WARN] plugins/specclaw-review/lib/review_core.py:786-803 — Complexity / Design adherence (spec drift)
**Problem:** `fix_proof` is now about 60 lines with two try blocks and a set union. The spec (FR-1, Approach) describes one rule: the intersection with `merge-base..HEAD`. The code also adds `own |= diff mb_base..base` (line 793), which appears only in the Edge Cases prose, not in FR-1. A reader of FR-1 would not expect the second source of "own" files. Quoted: `own |= set(git(cfg.root, "diff", "--name-only", "--no-renames", f"{mb_base}..{base}").splitlines())`.
**Fix:** Add the union to FR-1 in spec.md so the requirement and code agree. (The SKILL/docstring part is already deferred as B4.)

### [NOTE] plugins/specclaw-review/lib/review_core.py:793,800 — Correctness of error text
**Problem:** The `mb_base` merge-base lives in the second try block, so a failure there reports "the pre-fix commit ... cannot be read", while the real cause is a missing merge-base between the base branch and `base`. The reason does not say "merge-base" for that path. In practice the first merge-base (line 788) fails first for the missing and unrelated cases, so tests pass. The path is only reachable when `base` has unrelated history to the base branch but HEAD does not.
**Suggestion:** Compute `mb_base` in the first try block, so every merge-base failure gives the same fail-closed reason.

### [NOTE] .claude-plugin/marketplace.json:13 — Version bump
**Problem:** Every version goes 0.9.21 to 0.9.23, skipping 0.9.22. origin/main is at 0.9.21 (`"version": "0.9.21"` on 34e82a8). If 0.9.22 is not reserved for another in-flight change (for example PR #148), the gap is unexplained. AC-5 only asks for a bump.
**Suggestion:** Confirm 0.9.22 is taken elsewhere, or use 0.9.22.

## Verdict Rationale

The fix is correct as read. The merge-base intersection scopes the tests to the change's own files. The code-fix check and the `at` commit use the same own set. A missing or unrelated base branch fails closed with a merge-base reason and runs nothing. The tests cover the merged-main case with a marker file, cherry-pick and revert, the restore, delete and earlier-round union rows, and both no-merge-base cases. The mutation evidence in reports/T1.md shows these tests fail on the old behaviour. The remaining findings are a spec/code wording drift, an error message that names the wrong cause on a narrow path, and an unexplained version gap. None is blocking.

Verdict: APPROVED (0 BLOCK, 1 WARN, 2 NOTE)
