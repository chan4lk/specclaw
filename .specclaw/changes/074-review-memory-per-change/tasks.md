# Tasks: Review memory in one file per change

**Change:** 074-review-memory-per-change
**Created:** 2026-12-27
**Total Tasks:** 3

## Summary

One store change (tests first), then the version bump.

## Tasks

### Wave 1 — store

- [x] `T1` — Per-change memory files with combine-on-read
  - Files: plugins/specclaw-review/lib/review_memory.py, plugins/specclaw-review/mcp/server.py, plugins/specclaw-review/bin/specclaw-review, plugins/specclaw-review/tests/run-review-tests.sh
  - Estimate: medium
  - Kind: backend
  - Context: 40000
  - Notes: write the AC-1..AC-8 test cases first and see AC-1/AC-2/AC-3/AC-4/AC-5/AC-8 fail; then implement FR-1..FR-6.

### Wave 2 — release

- [x] `T2` — Bump plugin version to 0.9.24
  - Files: .claude-plugin/marketplace.json, plugins/*/.claude-plugin/plugin.json, plugins/*/.codex-plugin/plugin.json
  - Estimate: small
  - Kind: config
  - Context: 27000
  - Depends: T1
  - Notes: open PRs #148 and #150 both claim 0.9.22, so one of them must take 0.9.23; 0.9.24 clashes with neither.

### Wave 3 — review round 5 (final-pass majors B1, B6)

- [x] `T3` — Every memory writer needs a change, and a missing change is refused
  - Files: plugins/specclaw-review/lib/review_memory.py, plugins/specclaw-review/lib/review_core.py, plugins/specclaw-review/bin/specclaw-review, plugins/specclaw-review/mcp/server.py, plugins/specclaw-review/skills/learn/SKILL.md, plugins/specclaw-review/templates/claude-rule.md, plugins/specclaw-review/tests/run-review-tests.sh, plugins/specclaw-dash/hooks/core/actions.ts, plugins/specclaw-dash/hooks/register.tsx, plugins/specclaw-dash/README.md, plugins/specclaw-dash/tests/actions.spec.ts, plugins/specclaw-dash/tests/pane.test.tsx
  - Estimate: small
  - Kind: backend
  - Depends: T1
  - Notes: coordinator decision: `put`/`mark`/`compact`, CLI `learn --apply`/`--reject` and MCP `memory_put` refuse no change and write nothing; nothing writes `_repo.jsonl` (still read if present). compact of a change with no memory file, learn and memory_put naming a missing change folder are refused (B6). AC-10/AC-11 tests failed first.

---

## Legend

- `[ ]` Pending
- `[x]` Complete
