# Proposal: the review tool keeps a slashed base branch whole

**Created:** 2027-01-02
**Status:** ✅ Approved

Approved under the developer's standing SpecClaw-repo authority (2027-01-01), from the agent platform's
backlog entry of 2026-12-30: "specclaw-review base lookup strips 'batch/' prefix".

## Problem

`base_ref` (`plugins/specclaw-review/lib/review_core.py:221`) reads the base from `origin/HEAD` when
`git.base_branch` is unset, and keeps only the part after the LAST slash:
`head.rsplit("/", 1)[-1]`. When `origin/HEAD` points at an integration branch such as
`refs/remotes/origin/batch/2026-12-30-all` (the platform's test clones set `origin/HEAD` for the review
tools), the base becomes `2026-12-30-all`. Every `specclaw-review run`, `verdict` and fix proof then fails
with `base branch '2026-12-30-all' not found`. When the tail happens to name another branch, as with
`origin/HEAD -> origin/release/main`, it diffs against that branch (`origin/main`) without any error.

Reproduced on origin/main a206ecb (0.9.36) in a temp repo: with `git.base_branch: batch/2026-12-30-all`,
`base_ref` gives `origin/batch/2026-12-30-all` (correct). With no `git.base_branch` and `origin/HEAD` set to
`refs/remotes/origin/batch/2026-12-30-all`, it raises `base branch '2026-12-30-all' not found`.
`lib/base-ref.sh` and `hooks/branch.ts` give `batch/2026-12-30-all` for the same repo: they strip only
a leading `origin/`.

## Proposed Solution

One base-branch normalisation rule, written once per language and driven by one table: drop one
leading `refs/remotes/origin/`, `origin/` or `refs/heads/`, and never any other segment.

- `plugins/specclaw-review/lib/review_drift.py`: `branch_name(ref)` and `base_ref(cfg)` (moved here from
  `review_core.py`, which keeps a two-line delegate and is at its file-length baseline). Both the
  configured value and the `origin/HEAD` ref go through `branch_name`.
- `plugins/specclaw/lib/base-ref.sh`: `base_branch_name` (a stdin filter), used by `base_config_branch` and
  by `base_merge_base`'s `origin/HEAD` lookup.
- `plugins/specclaw/hooks/core/base.ts`: `baseBranchName`, used by `baseBranchFrom` and by
  `hooks/branch.ts` for `origin/HEAD`.
- `plugins/specclaw/tests/fixtures/base-branch.tsv` gains `batch/...`, `feature/x/y` and prefixed rows, and
  the review tests feed the same table to `review_core.parse_block` + `branch_name`.

## Scope

### In Scope
- The three files above, `hooks/branch.ts`, the review and drift tests, the fixture table, version files,
  `.specclaw/gate-baseline.json` (review_core.py's baseline is lowered, never raised).

### Out of Scope
- Other readers of `git.base_branch` (`specclaw-check-staged`, `specclaw-build`, `specclaw-pr`,
  `specclaw-update-status`, `specclaw-sync`'s `specclaw-azdo-pr`, `specclaw-fleet`'s `draft-pr.sh`). Each was
  read: none strips past a leading `origin/`, so none has this bug. Moving them onto the shared rule is a
  follow-up (they live in other plugins or carry their own parsers).
- Remotes other than `origin`: every caller assumes `origin` today.

## Impact

- **Size:** bounded
- **Files affected:** 5 plus tests and version files
- **Complexity:** small
- **Risk:** low: a name with no remote or heads prefix is returned unchanged; only prefixed names change.

## Open Questions

None.
