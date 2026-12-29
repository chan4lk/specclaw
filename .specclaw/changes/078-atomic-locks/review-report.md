**Verdict:** APPROVED

# Code Review Report: 078-atomic-locks

**Reviewed:** 2026-12-29
**Scope:** `git diff bbe3f2a..HEAD -- plugins/` (code: specclaw-change-lock, specclaw-browser-lock; tests; 0.9.27 bumps). design.md absent, skipping D8. Items in round-*.json, follow-ups.md and decisions.md are not repeated.

## Findings

### [NOTE] plugins/specclaw/bin/specclaw-browser-lock:251 and specclaw-change-lock:138 — Correctness (sourced callers)
**Problem:** `exec 9<"$1"` takes fd 9 with no check that the caller has not already opened it. A caller that sources `specclaw-browser-lock` and uses fd 9 has it replaced, and `claim_unguard` (`exec 9<&-`) then closes it. The spec's sourced-caller edge case covers only the guard being dropped on every return path, and every return path of `cmd_acquire` does drop it. fd 9 is the spec's chosen fd (FR-1), so this is recorded rather than asked for a fix.
**Suggestion:** None needed now.

### [NOTE] plugins/specclaw/bin/specclaw-change-lock:171-175 — Correctness (checked, no defect)
The guard is taken before the first `mkdir` and is held through the degenerate clear, the stale `--force` clear and `write_meta`. Every `rm -rf` plus re-`mkdir` runs inside the critical section, which closes the "degenerate" race that the spec describes. On a crash the kernel frees the guard. `release` takes the same guard and falls back to a plain `rm -rf`, so it stays idempotent and exits 0. The browser-lock `cmd_acquire` drops the guard on the claim, the no-slot pass and the fail-open path. No guard is held across `sleep`.

## Count
0 findings BLOCK, 0 WARN, 2 NOTE (both non-actionable).

## Verdict Rationale
The product change is minimal, matches FR-1 to FR-5 and NFR-1 (no timeout, retry or sleep added to product code), and honours R4: it adds no timeout. Scope is limited to the two scripts, their two suites and the version bumps. I found no correctness, security, simplicity or scope defect beyond what the earlier review rounds and follow-ups already record.
