# Code Review Report: 074-review-memory-per-change

**Reviewed:** 2026-12-27
**Model:** Sonnet 5.5
**Verdict:** APPROVED_WITH_NOTES

## Summary

5 findings: 0 BLOCK, 2 WARN, 3 NOTE

Scope: `git diff 34e82a8..HEAD -- plugins/`. design.md absent, skipping D8. D9: all changed files are in tasks.md `Files:` (version bumps under T2), no scope creep.

## Findings

### [WARN] plugins/specclaw-review/lib/review_memory.py:36 — Correctness (reader behaviour)
**Problem:** `_read` now catches only `except FileNotFoundError:`. The old `load` caught every `OSError` and returned empty. `query`, `closest` and `learn_candidates` all go through `load`, so an unreadable memory file (permissions, a directory in the way) now raises from the readers too. Only the `recall` hook is guarded (`except Exception` at hooks/recall:103). The CLI `memory query` and `learn` catch only `rc.ReviewError` (bin/specclaw-review:125), and MCP `memory_query` gets a raw traceback. The change is right for the write paths (no rewrite after a failed read). The spec says reader output is unchanged (NFR-1) but does not mention this reader behaviour change, and no test covers a reader on an unreadable file.
**Fix:** Either record the decision in spec.md and add a reader case to the "unreadable memory file" test, or wrap the `OSError` as `ReviewError` in `load`'s callers so the CLI prints a message instead of a traceback.

### [WARN] plugins/specclaw-review/lib/review_core.py:1050 — Design (parallel-branch goal)
**Problem:** `mem.mark(cfg.mem_dir, picked, "rejected", key="learn")` (and line 1069, `mem.mark(..., "ruled")`) pass no change. Every `learn --reject` and `learn --apply` on any branch therefore writes the one shared `_repo.jsonl`, which is the shared-file conflict this change removes. Two branches that each run `learn` will both edit `_repo.jsonl`. The `*.jsonl merge=union` attribute (GITATTR_LINE) mostly hides this. But a union merge of two edited versions of one stub leaves two lines for one fp, and `_read` keeps only the last. One branch's mark can then be lost, or its `marked` stamps. Neither the spec nor the tests cover this. FR-4 only says no change means `_repo`.
**Fix:** Accept and document it (marks are rare, and union plus newest-wins is good enough). Or pass the active change to `mark` where it is known.

### [NOTE] plugins/specclaw-review/lib/review_memory.py:74-76 — Correctness (mark ordering)
**Problem:** `max(marks, key=lambda r: r.get("marked", {}).get(key, ""))` compares the stamps (`f"{time.time():.6f}"`) as strings. Same-width timestamps order correctly until the year 2286, so this is correct in practice. The test stamps `"1.0"` and `"0.5"` only compare correctly because they begin with a lower digit or a `.`. A numeric compare, or a zero-padded stamp, would remove the fragility.
**Suggestion:** `key=lambda r: float(r.get("marked", {}).get(key) or 0)`.

### [NOTE] plugins/specclaw-review/lib/review_memory.py:25-28 — Security (name check)
**Problem:** `_file` rejects the legacy name with a case-sensitive test (`change in (".", "..", LEGACY[:-6])`). On a case-insensitive filesystem (Windows, default macOS), `Findings` resolves to `Findings.jsonl`, which is the legacy file, and `put` would write it. The change name comes from a caller (MCP `memory_put`). Risk is low: names are `NNN-slug`, and `/` and `\` are refused.
**Suggestion:** Compare `change.lower()`.

### [NOTE] plugins/specclaw-review/tests/run-review-tests.sh:719 — Test quality
**Problem:** The AC-6 mutant check passes whenever the mutated module fails for any reason, including a syntax or import error (`! python3 ... 2>/dev/null`). The `grep -qF` guard proves the pattern exists. It does not prove the mutant imports and fails on an assertion. I checked both mutants by reading the code. `count=max(` breaks the count assertion, and `min(marks,` breaks the 004-d status assertion, so they are caught for the right reason today. The combine test is otherwise meaningful: it covers the sum, worst severity, file union, earliest record, legacy `ruled` against fresh `active`, an older stamp losing, a stub adding no count, and compact leaving the other files and legacy bytes alone.
**Suggestion:** Optionally require the mutant to import (`python3 -c "import review_memory"` with the same path) before treating a failure as a catch.

## Checked, no finding

- Combine rules (`_combine`) match FR-3. Count is the sum, with stubs counting 0. Severity is the worst, with ties going to the earliest. `files` is the sorted union. `first` and `last` are the earliest and latest. `rule`, `lesson` and `change` come from the earliest real record, by `first` and then file order (legacy first, then name order). `status` and `learn` use the newest stamp. An unstamped non-default value counts as oldest, and a fresh `active` is excluded, so it never undoes a legacy `ruled`. `marked` is popped from combined entries, and a single record is returned as stored.
- Stub logic is sound. `mark` writes a count-0 stub only for fingerprints known in the combined view, and returns the distinct count. `put` turns a stub into a real record while keeping its marks (`{**e, **own[fp], "count": 1}`). A lone stub is dropped by `load`. `compact` pins a stub whose fp is held in another file, so a retired mark is not lost.
- Legacy single-file data loads exactly as stored (AC-3 test compares `load(d) == recs`, and the legacy bytes are unchanged after a `put`). Duplicate-fp lines within one file are deduplicated, last wins, as the spec says.
- `put` builds `added`/`bumped`/`total` from the combined view. A repeated fp inside one batch still bumps.
- `compact` rewrites only its own file. The retired drop and the decay drop apply to non-shared entries. Pinned entries are exempt from the `max_entries` cap, which is acceptable. The legacy file is never compacted. This follows the FR-5 decision, but note that legacy retired or stale entries now persist for good.
- FR-6 refusal runs before any read or write in `put`, `mark` and `compact`.
- CLI and MCP compact accept an optional change, and the output names the file.

## Verdict Rationale

The combine, mark and stub, and compact logic implements FR-1 to FR-6 correctly. Reader output is unchanged for legacy single-file data, and the 074 tests exercise what they claim. I found no correctness or security defect that blocks the merge. Two WARNs remain. One is the reader error-handling change, which the spec does not state and no test covers. The other is the `learn` marks that still funnel every branch into one `_repo.jsonl`. The NOTEs are optional hardening. Verdict: APPROVED_WITH_NOTES.
