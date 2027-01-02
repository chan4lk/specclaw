# Proposal: verdict exempts a pure base-branch merge after the final pass

**Created:** 2027-01-02
**Status:** ✅ Approved

Approved under the developer's standing SpecClaw-repo authority (2027-01-01); the coordinator approved this
change's scope on 2027-01-02 (from 082's verify follow-up).

## Problem

`specclaw-review verdict` counts a merge of the base branch as "code changed after the final pass".
`_final_pass_drift` (`plugins/specclaw-review/lib/review_core.py:928`) diffs the final-pass commit against
HEAD and allows only record paths, so a merge of `origin/main` brings the base's own code into that diff.
Every change that merges the base after its final pass (to take a version bump or resolve a conflict) then
exits 1 and needs one more `--final`. It happened on 082 (PR #159): merge a69aa05, verdict exit 1, round 6.

## Proposed Solution

Keep today's rule (only records after the final pass), and add one exemption that fails closed. A set of
commits after the final pass is exempt only when ALL hold:

- every first-parent commit after the final pass is records-only or a two-parent merge whose second parent
  is reachable from the configured base branch;
- the branch's own diff against the NEW merge-base (HEAD with the base) is identical to its own diff
  against the OLD merge-base (the final-pass commit with the base): same paths, modes and blob ids, record
  files left out, and in plugin manifests (`.claude-plugin/` or `.codex-plugin/` `plugin.json`,
  `marketplace.json`) the `"version"` lines left out.

Anything else is drift, as today: a hand edit in the merge, a conflict resolution that changes branch code,
a merge of a non-base branch, a code commit, or a check that cannot be computed (a git error is drift).
The same rule serves `verdict --head` (with its `.specclaw/`-only record rule) and the fix proof, which
all call `_final_pass_drift`.

## Scope

### In Scope
- `plugins/specclaw-review/lib/review_drift.py` (new: the drift check moves here; `review_core.py` is at its
  file-length baseline and may not grow), `lib/review_core.py`, `skills/review/SKILL.md`,
  `tests/run-drift-tests.sh` (new) and its CI step, `.specclaw/gate-baseline.json`, version files.
- Records-only: archive 082-review-tool-exit-codes.

### Out of Scope
- A separate version-bump commit after the merge (not a merge: still drift; bump inside the merge).
- Ignoring hunk context moved by base edits to a file the branch also changes (blob ids differ: drift).

## Impact

- **Size:** bounded (alters the existing verdict drift rule)
- **Files affected:** 6 plus version files
- **Complexity:** small
- **Risk:** low — the exemption only turns an exit 1 into 0 when every condition holds; errors stay drift.

## Open Questions

None.
