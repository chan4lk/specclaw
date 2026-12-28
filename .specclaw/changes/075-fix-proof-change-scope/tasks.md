# Tasks: Fix proof runs only the tests this change touched

**Change:** 075-fix-proof-change-scope
**Created:** 2026-12-28
**Total Tasks:** 2

## Summary

Test first: reproduce the merged-main selection, then scope it to the merge-base diff with a fail-closed
path, then bump the version.

## Tasks

### Wave 1

- [x] `T1` — Scope fix-proof tests to the change's own diff, fail closed without a merge-base (AC-1, AC-2, AC-3, AC-4)
  - Files: plugins/specclaw-review/lib/review_core.py, plugins/specclaw-review/tests/run-review-tests.sh, plugins/specclaw-review/skills/review/SKILL.md
  - Estimate: small
  - Kind: backend
  - Context: 40000
  - Notes: the two files are 109 KB whole, but the task reads only `fix_proof()` with `base_ref()` (about
    80 lines) and the fix-proof block of the test suite (about 100 lines): 26000 start-up + about 9000
    read + about 4000 typed. Splitting would part the test from its code. Then: failing-first test (branch merges main that adds a failing test with a marker), then the
    fix, then put the old selection back and confirm the test fails.

### Wave 2

- [x] `T2` — Bump every plugin and marketplace version (AC-5)
  - Files: .claude-plugin/marketplace.json, plugins/specclaw/.claude-plugin/plugin.json, plugins/specclaw/.codex-plugin/plugin.json, plugins/specclaw-bf/.claude-plugin/plugin.json, plugins/specclaw-bf/.codex-plugin/plugin.json, plugins/specclaw-sync/.claude-plugin/plugin.json, plugins/specclaw-sync/.codex-plugin/plugin.json, plugins/specclaw-extras/.claude-plugin/plugin.json, plugins/specclaw-extras/.codex-plugin/plugin.json, plugins/specclaw-review/.claude-plugin/plugin.json, plugins/specclaw-review/.codex-plugin/plugin.json, plugins/specclaw-fleet/.claude-plugin/plugin.json, plugins/specclaw-fleet/.codex-plugin/plugin.json, plugins/specclaw-dash/.claude-plugin/plugin.json, plugins/specclaw-dash/.codex-plugin/plugin.json
  - Estimate: small
  - Kind: config
  - Context: 32000
  - Depends: T1
