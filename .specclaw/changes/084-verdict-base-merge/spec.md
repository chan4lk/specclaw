# Spec: verdict exempts a pure base-branch merge after the final pass

**Change:** 084-verdict-base-merge
**Created:** 2027-01-02
**Status:** 🟡 Draft

## Requirements

- **FR-1** `_final_pass_drift(cfg, fsha, to, allowed)` keeps today's result when the net diff `fsha..to`
  touches only `allowed` paths (`(+ records-only commits)`) and when `fsha` is not in `to`'s history.
- **FR-2** Otherwise the commits are exempt (`(+ base merge, branch diff unchanged)`) only when:
  (a) each commit of `git rev-list --first-parent fsha..to` is either a one-parent commit whose own paths
  (`diff-tree --root`) are all `allowed`, or a merge with exactly two parents whose second parent is an
  ancestor of `base_ref(cfg)`; (b) `merge-base --all` of `fsha` and of `to` with the base each give exactly
  one commit; (c) the branch's own diff at `to` (new merge-base → `to`) equals its own diff at `fsha`
  (old merge-base → `fsha`), compared as `--raw --no-renames --no-abbrev` entries (path, modes, blob ids),
  `allowed` paths left out; for a plugin manifest (`plugin.json` or `marketplace.json` directly under a
  `.claude-plugin/` or `.codex-plugin/` folder) the entry is its modes and its old and new text without
  lines that hold only `"version": "<string>"` (optional comma), dropped when both sides are equal.
- **FR-3** Any other case is drift, `(code changed after the final pass)`; a git error or an unexpected
  shape during the check is drift with the reason appended, never an exemption and never a crash.

## Acceptance Criteria

- **AC-1** Pure base merge after the final pass: `verdict` exit 0.
- **AC-2** Base merge whose conflict resolution edits a branch file, a hand edit inside a base merge, and a
  clean base merge that edits another hunk of a branch file (its pre-image blob moves; byte-identical rule,
  review round 1 B1 declined): `verdict` exit 1.
- **AC-3** Merge of a non-base branch after the final pass: exit 1.
- **AC-4** A normal code commit after the final pass: exit 1 (as today).
- **AC-5** Base merge that also bumps only the version lines of the plugin manifests and marketplace.json:
  exit 0; a base merge that changes a manifest's non-version line: exit 1; a branch that changed a manifest
  beyond its version before the final, then a base merge re-bumping only the version: exit 0.
- **AC-6** A git failure inside the check: drift (`_final_pass_drift` returns not-ok with the reason), no
  exception.
- **AC-7** Each AC-1..AC-6 row fails on origin/main's code (red log) or holds there already (AC-2/3/4/6,
  stated), passes after; mutations "drop the diff-equality check" and "accept any merge" are each caught
  (`reports/T2.md`).
- **AC-8** `specclaw-file-length .` exit 0 with `review_core.py` shorter and its baseline lowered; the new
  module under 500 lines; `specclaw-verify size` ≤ 400; every plugin and marketplace version the next patch
  above origin/main at merge time.

## Approach

One decision: the check compares the branch's own raw diff (blob ids) at the final pass and at HEAD, each
against its own merge-base with the base, so any hand edit, resolution or non-base content changes it.

| File | Change |
|------|--------|
| `plugins/specclaw-review/lib/review_drift.py` | new: `final_pass_drift` (moved) + the base-merge exemption |
| `plugins/specclaw-review/lib/review_core.py` | `_final_pass_drift` becomes a two-line delegate |
| `plugins/specclaw-review/skills/review/SKILL.md` | the exemption in steps 4 and the PR status |
| `plugins/specclaw-review/tests/run-drift-tests.sh` | new: AC-1..AC-6 rows (run-review-tests.sh is 1194 lines) |
| `.github/workflows/ci.yml` | runs the new suite |
| `.specclaw/gate-baseline.json` | review_core.py entry lowered |
| version files | next patch above origin/main |

## Gaps

None yet.
