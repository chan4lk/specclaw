# Spec: Fix proof runs only the tests this change touched

**Change:** 075-fix-proof-change-scope
**Created:** 2026-12-28
**Status:** 🟡 Draft

## Overview

`fix_proof()` selects its tests from `git diff --diff-filter=AM {base}..HEAD`. A carried finding keeps
round 1's pre-fix commit as `base`, so after the branch merges its base branch the list holds every test
the merge brought in. On bistec-agent-platform change 329 that was 34 unrelated test files (363 files
against the change's 27). The proof timed out at 900 s every round and the carried majors stayed
"fix not proven" forever.

## Requirements

### Functional Requirements

- **FR-1** The proof's tests are the test files in the `{base}..HEAD` list that are also in
  `git diff --name-only {merge-base}..HEAD`, the change's own diff against
  `git merge-base <base_ref(cfg)> HEAD`, or in `git diff --name-only $(git merge-base <base_ref(cfg)> base)..base`,
  the change's diff at the pre-fix commit. The same set decides whether the fix changed code.
- **FR-2** If the merge-base cannot be computed (base branch missing, no common history), the proof is
  `not_proven`, runs no test, and its reason says the merge-base could not be computed.
- **FR-3** A test-only fix still runs on the code before the change; that commit is the same merge-base.

### Non-Functional Requirements

- **NFR-1** No timeout or limit changes.
- **NFR-2** Python stdlib only; no new helper beyond what `fix_proof()` needs.

## Acceptance Criteria

- **AC-1** A branch that merges main after the pre-fix commit, where main adds a failing test file: the
  proof is `proven`, its `tests` list only the change's test, and main's test never runs (it writes a
  marker file that must not exist).
- **AC-2** The same case on the old selection fails AC-1 (mutation check).
- **AC-3** A missing base branch, and a base branch with no common history: the proof is `not_proven`,
  the reason names the merge-base, and the major is carried.
- **AC-4** The whole specclaw-review suite passes, including the existing fix-proof cases.
- **AC-5** Every plugin and marketplace version is bumped (R1).

## Edge Cases

- A file both main and the change touched stays in the list: it is in the change's own diff.
- A fix that puts a file the change wrote back to the base branch's content (by checkout or by a revert of
  the change's own commit), or deletes a file the change added, drops it from the net diff; a file in `git diff --name-only $(git merge-base <base_ref> base)..base` (the change's diff at the
  pre-fix commit) still counts as the change's own, so that fix is a code fix run on `base`.
- A stale local `origin/<branch>` gives an older merge-base and a wider list (out of scope).

## Approach

One decision: scope by the merge-base diff (what the PR shows) rather than first-parent history, so
conflict resolutions made in merge commits still count as the change's own. The merge-base comes from
`base_ref(cfg)`, the repo's existing target-branch rule.

File map:
- `plugins/specclaw-review/lib/review_core.py` — `fix_proof()`: compute the merge-base first (fail
  closed), intersect the test list, reuse it as the test-only `against`.
- `plugins/specclaw-review/tests/run-review-tests.sh` — AC-1 and AC-3 cases.
- `plugins/specclaw-review/skills/review/SKILL.md` — one sentence on the selection and the no-merge-base case.
- Version files listed under `plugin.version_files` plus the other `plugin.json` manifests and
  `.claude-plugin/marketplace.json` — AC-5.
