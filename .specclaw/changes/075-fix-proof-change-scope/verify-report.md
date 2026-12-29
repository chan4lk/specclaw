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

## After merging upstream main (#148, #150)

**Merged:** 2026-12-28. Merges 84e6738 (#148, 48cc832) and c9df5ec (#150, 15d7cf9); code at 46c70f2, tests at 64f161c, final pass at 64f161c.

- Versions stay 0.9.23 (main is 0.9.22).
- `fix_proof` keeps #148's structure and statuses, with 075's own-files rule on top. `failed` is used only when the tests pass on the pre-fix code. `against` is recorded before the `test_command` check. The `_gone` filter stays. The tests and the code-fix check both come from `changed_files(cfg, base)` (the change's own commits, as the review sees them), narrowed to `own`. `own` is the merge-base..HEAD diff plus `mb_base..base`. A missing merge-base stays `not_proven` and names the merge-base. AC-1's selection line is now `changed = [f for f in changed_files(cfg, base) if f in own]`.
- Selection: both candidate rules pass all 42 fix-proof rows from #148 and 075. The candidates are main's `changed_files` and 075's `base..HEAD --diff-filter=AM`, each narrowed to `own`. Main's rule was kept because it is #148's structure, and because one list then feeds both the tests and the code-fix check.
- 075's after-merge row now uses its own repo directory (`fpmo`). #148's after-merge row already uses `fpm`, and `mkrepo` cannot reuse a directory.
- The fix_proof docstring now names the pre-fix-commit clause, which closes follow-up B4.

| Command | Exit | Result |
|---|---|---|
| `bash plugins/specclaw-review/tests/run-review-tests.sh` (WSL, c9df5ec) | 0 | 177 PASS, 0 FAIL |
| `bash plugins/specclaw/tests/run-screenshot-tests.sh` (new CI step from #150, WSL, 46c70f2) | 0 | all passed |
| fix-proof block, mutant: `mb_base..base` union removed | 1 | checkout, revert, deleted, earlier rows FAIL |
| fix-proof block, mutant: own from round 1's head only | 1 | deleted, earlier rows FAIL |
| fix-proof block, mutant: `f in own` dropped (`changed = changed_files(...)`) | 1 | cherry-pick, revert rows FAIL |
| fix-proof block, mutant: no merge-base falls back instead of failing closed | 1 | missing-base-branch row FAIL |
| fix-proof block, mutant: a pass on the pre-fix code gives `not_proven` (#148's split) | 1 | AC-5 failed, test-only failed, recorded-run-never-overrides rows FAIL |
| fix-proof block, mutant: `f in own` dropped for the tests only | 0 | no row fails: gap, see below |

**Local review after the merge:** round 7 (`--since de7c35c`, sonnet) was clean, 0/0/0. It saw only the non-merge commit, because `--since` reads `--no-merges --first-parent`. Round 8 (`--final`, opus) reviewed the whole diff against 15d7cf9, including the resolved `fix_proof`, and was clean, 0/0/0. Verdict: `Review: CLEAN — 8 rounds, final pass 13da96079a, models sonnet/opus; last round 0/0/0 b/M/m`.

**Gap closed (64f161c, test only):** under main's selection a merge never adds tests, so the own-files filter on the tests matters only when a base-branch test arrives as a non-merge commit, such as a cherry-pick. Before 64f161c no row failed when `f in own` was dropped for the tests only. The new row "fix proof: a base-branch test cherry-picked onto the branch is not the change's own and never runs" covers it.

| Command | Exit | Result |
|---|---|---|
| fix-proof block at 64f161c, merged code | 0 | 43 PASS |
| fix-proof block at 64f161c, mutant: `f in own` dropped for the tests only | 1 | the cherry-picked-test row FAILs |
| `bash plugins/specclaw-review/tests/run-review-tests.sh` (WSL, 64f161c) | 0 | 178 PASS, 0 FAIL |

Round 9 (`--final`, opus) was `not_run`, because the backend exited 0 but its output held no JSON array of findings, so it gave no verdict. Round 10 (`--final`, opus, same head 64f161c) reviewed the whole diff against 15d7cf9 and was clean, 0/0/0.
