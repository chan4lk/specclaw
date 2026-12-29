# Proposal: Review memory in one file per change

**Created:** 2026-12-27
**Status:** ✅ Approved

## Problem

specclaw-review keeps all review memory in one file, `.specclaw/review-memory/findings.jsonl`.
`put` appends new records at the end of that file and edits repeats in place; `mark` and `compact`
rewrite it. Every change branch therefore edits the same file at the same place, so every open PR
conflicts with the base branch as soon as another one merges. `merge=union` hides this for a local
`git merge`, but Azure DevOps server merges ignore it, so PRs block until someone pushes a
records-only "anchor" commit, which costs a pipeline run each time. The cause is the shared file,
not the merge driver.

## Proposed Solution

One file per change: `.specclaw/review-memory/<change>.jsonl`.

- `put` and `mark` write only the current change's file. A call with no change (MCP `memory_put`
  without one, `learn --apply`, `learn --reject`) writes `_repo.jsonl`.
- `load` reads the legacy `findings.jsonl` (read-only from now on, never written again) and every
  other `*.jsonl` in the folder, and combines records with the same fingerprint into one entry:
  count = sum of the counts (today a repeat adds 1 per `put`, so the sum gives the number
  readers would have seen with one file), worst severity, union of files, earliest `first`, latest
  `last`; `status`/`learn` come from the newest mark.
- `compact` rewrites only the current change's file (`_repo.jsonl` with no change), so it can never
  touch another change's file.
- Reader output stays identical for existing single-file data.

## Scope

### In Scope
- `plugins/specclaw-review/lib/review_memory.py` (load/save/put/mark/compact).
- Optional `change` argument on MCP `memory_compact` and CLI `memory compact`.
- Tests in `plugins/specclaw-review/tests/run-review-tests.sh`.
- Version bump.

### Out of Scope
- Moving existing records out of `findings.jsonl` (it stays as the read-only legacy file).
- Removing the `merge=union` attribute (still useful for branches built with an older plugin).
- Platform-side follow-ups (image pin, laptop plugin update, retiring anchor.py).

## Impact

- **Size:** bounded (alters the existing review-memory store; no new interface)
- **Files affected:** 4 (estimated)
- **Complexity:** small
- **Risk:** low (readers keep one entry per fingerprint; legacy data is read unchanged)

## Open Questions

- None. Approach chosen as option (b) in the platform coordinator's brief.

---

**To proceed:** Review this proposal and approve to begin planning.
