**Verdict:** PASS

# Verification Report: 075-fix-proof-change-scope

**Verified:** 2026-12-28 (verify agent: sonnet; code at e1dba65, records at fcdbeef)

## Acceptance Criteria

- AC-1: pass — `fix_proof` keeps only `{base}..HEAD` tests that are in `own` (`rec["tests"] = [f for f in changed if is_test(f) and f in own]`). The row "fix proof after a merge of main runs only the tests this change touched" asserts `proven`, `tests == tests/check_fix.sh`, and that main's test marker was never written. It passes.
- AC-2: pass — T1.md: with the old selection line (`[f for f in changed if is_test(f)]`) the suite gives 160 PASS, 1 FAIL (that row). The mutant ran main's test and said "the changed tests fail on HEAD (exit 1)". The pre-fix code fails the 3 new rows.
- AC-3: pass — with no merge-base, `except ReviewError` returns `not_proven` before any test is selected. The reason names the merge-base. Both the missing and unrelated base-branch rows assert `not_proven`, `tests == []`, and the major carried.
- AC-4: pass — `bash plugins/specclaw-review/tests/run-review-tests.sh` at e1dba65, in the WSL CI clone: exit 0, 167 PASS, 0 FAIL.
- AC-5: pass — all 14 plugin manifests and the 7 marketplace entries read 0.9.23. 0.9.22 is skipped on purpose, because upstream PR #148 bumps to 0.9.22.

Review-fix evidence (rounds 3–5): the restore-to-base table (checkout, revert, deleted, earlier) asserts `against == $H1`. Mutants, recorded in T1.md:
- `own |= diff mb_base..base` removed: all 4 rows fail.
- `own` from only the change's original commits: deleted and earlier fail. At 2f372e9 the old earlier row passed under this mutant.

## Commands

| Command | Exit | Result |
|---|---|---|
| `specclaw-validate-change .specclaw 075-fix-proof-change-scope verify` | 0 | Ready for verify |
| `specclaw-verify size .specclaw 075-fix-proof-change-scope` | 0 | size cap: 67 production lines against origin/main @ 34e82a8a81 (cap 400) |
| `specclaw-verify collect` | 0 | no build test/lint/build commands configured |
| `bash plugins/specclaw-review/tests/run-review-tests.sh` (CI step, WSL) | 0 | 167 PASS, 0 FAIL |
| `specclaw-review verdict --change 075-fix-proof-change-scope` | 0 | see below |

Screenshots: none, because this is not a UI change. E2E: not configured.

**Local review:** Review: CLEAN (+ records-only commits) — 6 rounds, final pass e1dba65bdc, models sonnet/opus; last round 0/0/1 b/M/m

**Code Review:** APPROVED — 3 findings: 0 BLOCK, 1 WARN, 2 NOTE. The WARN (FR-1 lacked the pre-fix-commit clause) is fixed in spec.md. The notes are the `mb_base` error wording and the version gap; the gap is explained under AC-5.
