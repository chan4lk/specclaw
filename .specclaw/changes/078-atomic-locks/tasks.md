# Tasks: Change and browser locks stay exclusive under racing acquires

**Change:** 078-atomic-locks
**Created:** 2026-12-29
**Total Tasks:** 2

## Summary

Test first: the two stress cases fail on Ubuntu 26.04 against the plain `mkdir` claim. Then the
guard in both lock scripts makes them pass. Then the version bump.

## Tasks

### Wave 1 — the guard and its stress cases

- [x] `T1` — flock(2) claim guard in change-lock and browser-lock; racing-acquirer stress cases (AC-1, AC-2, AC-3, AC-4)
  - Files: plugins/specclaw/bin/specclaw-change-lock, plugins/specclaw/bin/specclaw-browser-lock, plugins/specclaw/tests/run-change-lock-tests.sh, plugins/specclaw/tests/run-memory-parallelism-tests.sh
  - Estimate: small
  - Kind: backend
  - Context: 52000
  - Notes: stress cases first; confirm they fail on WSL Ubuntu 26.04 against origin/main scripts (mutation), then pass with the guard. Reproduction numbers and the no-perl check go in reports/T1.md.

### Wave 2 — version

- [x] `T2` — Version bump to 0.9.27 (AC-5)
  - Files: .claude-plugin/marketplace.json, plugins/specclaw/.claude-plugin/plugin.json, plugins/specclaw/.codex-plugin/plugin.json, plugins/specclaw-bf/.claude-plugin/plugin.json, plugins/specclaw-bf/.codex-plugin/plugin.json, plugins/specclaw-sync/.claude-plugin/plugin.json, plugins/specclaw-sync/.codex-plugin/plugin.json, plugins/specclaw-extras/.claude-plugin/plugin.json, plugins/specclaw-extras/.codex-plugin/plugin.json, plugins/specclaw-review/.claude-plugin/plugin.json, plugins/specclaw-review/.codex-plugin/plugin.json, plugins/specclaw-fleet/.claude-plugin/plugin.json, plugins/specclaw-fleet/.codex-plugin/plugin.json, plugins/specclaw-dash/.claude-plugin/plugin.json, plugins/specclaw-dash/.codex-plugin/plugin.json
  - Estimate: small
  - Kind: config
  - Context: 32000
  - Depends: T1

---

## Legend

- `[ ]` Pending
- `[~]` In Progress
- `[x]` Complete
- `[!]` Failed
- `[>]` Deferred

## Status Log
- 2026-12-28 22:54 UTC — T1: pending → complete
