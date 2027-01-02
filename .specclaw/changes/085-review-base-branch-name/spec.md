# Spec: the review tool keeps a slashed base branch whole

**Change:** 085-review-base-branch-name
**Created:** 2027-01-02
**Status:** 🟡 Draft

## Requirements

- **FR-1** One rule turns a configured base or a remote ref into a branch name: drop one leading
  `refs/remotes/origin/`, `origin/` or `refs/heads/` (checked in that order), and keep every other segment.
  `batch/2026-12-30-all` and `feature/x/y` are unchanged; `originals/x` is unchanged.
- **FR-2** The rule is `branch_name` in `review_drift.py`, `base_branch_name` in `lib/base-ref.sh` and
  `baseBranchName` in `hooks/core/base.ts`; `tests/fixtures/base-branch.tsv` drives all three readers
  (`base_config_branch`, `baseBranchFrom`, `review_core.parse_block` + `branch_name`).
- **FR-3** `base_ref(cfg)` applies the rule to `git.base_branch` and to the full `origin/HEAD` ref, then
  prefers `origin/<name>` over `<name>`, as today.
- **FR-4** `base_merge_base` and `hooks/branch.ts` apply the rule to `origin/HEAD`.

## Acceptance Criteria

- **AC-1** No `git.base_branch`, `origin/HEAD -> origin/batch/2026-12-30-all`: `base_ref` gives
  `origin/batch/2026-12-30-all`, and `specclaw-review run` diffs against it (exit 0). Red on main.
- **AC-2** No `git.base_branch`, `origin/HEAD -> origin/release/main` while `origin/main` also exists:
  `base_ref` gives `origin/release/main`, not `origin/main`. Red on main.
- **AC-3** `git.base_branch` of `batch/2026-12-30-all`, `origin/batch/2026-12-30-all` and
  `refs/heads/batch/2026-12-30-all`, with both the local and the remote branch present: each gives
  `origin/batch/2026-12-30-all` (the first two hold on main; the third is red on main, where the local
  branch wins).
- **AC-4** The fixture table has rows for `batch/...`, nested `feature/x/y`, `origin/`,
  `refs/remotes/origin/` and `refs/heads/` prefixes and a name that only starts with "origin"; the bash,
  TypeScript and Python readers all pass every row.
- **AC-5** Mutations, each in all three languages: strip at the last slash; strip any first segment. Each is
  caught by the table or the AC-1/AC-2 rows (`reports/T1.md`).
- **AC-6** `specclaw-file-length .` exit 0 (review_core.py shorter, baseline lowered); `specclaw-verify
  size` ≤ 400; every plugin and marketplace version is the next patch above main's.
