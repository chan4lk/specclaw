# Proposal: Fix proof runs only the tests this change touched

**Created:** 2026-12-28
**Status:** ✅ Approved

## Problem

`fix_proof()` in `plugins/specclaw-review/lib/review_core.py` picks the tests to run with
`git diff --name-only --diff-filter=AM {base}..HEAD`. For a carried finding `base` stays at round 1's
pre-fix commit. Once the PR branch merges the base branch, that diff also holds every file the merge
brought in.

Seen on change 329 of bistec-agent-platform (`handover-8.md`, `rv/rv-final6.log`): the branch merged main
twice, so `base..HEAD` was 363 files against the change's 27. The proof ran 34 test files that came from
main (Go packages, Python tests doing apt-get and pip, npm ci). It always hit the 900 s limit and said
"the tests timed out", so the two carried majors were re-filed as "fix not proven" every round, even on
an idle machine.

## Proposed Solution

Keep only the files this change touched. Intersect the `{base}..HEAD` list with
`git diff --name-only {merge-base}..HEAD`, where the merge-base is `git merge-base <base_ref(cfg)> HEAD`.
`base_ref(cfg)` is the repo's existing way of naming the target branch: `git.base_branch`, else
`origin/HEAD`, else `main`, preferring `origin/<branch>`.

Fail closed: if the merge-base cannot be computed (no base branch, no common history), the proof is
`not_proven` and its reason says the merge-base could not be computed. It never runs nothing and calls
it proven.

No timeout changes.

## Scope

### In Scope
- `fix_proof()` test selection in `plugins/specclaw-review/lib/review_core.py`.
- A regression test in `plugins/specclaw-review/tests/run-review-tests.sh`: a branch that merges main
  after the pre-fix commit, where main brings its own test file.
- A fail-closed test: a missing base branch gives `not_proven` with a merge-base reason.
- Version bump on every plugin and the marketplace.

### Out of Scope
- The 900 s `timeout_seconds` and any other limit.
- `changed_files()` and the code-fix check (already first-parent, no merges).
- Open PR #148 (own-commit selection, `failed` vs `not_proven`, recorded proofs). This change is the
  narrow fix on main; whichever merges second resolves the overlap.

## Impact

- **Size:** bounded (alters one existing function and its tests)
- **Files affected:** 2 plus version files (estimated)
- **Complexity:** small
- **Risk:** low (a proof can only run fewer tests; the failure path is `not_proven`, which already exists)

## Open Questions

- A stale local `origin/<branch>` (not fetched since the last merge) gives an older merge-base and so a
  wider list. The review already depends on that ref elsewhere; not addressed here.

---

**To proceed:** Review this proposal and approve to begin planning.
