# Tasks: Baseline for the repo-wide verify gates

**Change:** 076-gate-baseline
**Created:** 2026-12-28
**Total Tasks:** 3

## Summary

Test first: the baseline rows fail on main's tools, then the shared module and the two tools make them
pass; then docs and the version bump.

## Tasks

### Wave 1

- [x] `T1` — Shared gate baseline module and preset-check support (AC-1, AC-2, AC-3, AC-4, AC-5, AC-6)
  - Files: plugins/specclaw/lib/gate_baseline.py, plugins/specclaw/bin/specclaw-preset-check, plugins/specclaw/tests/run-preset-check-tests.sh
  - Estimate: medium
  - Kind: backend
  - Context: 40000
  - Notes: failing-first rows, then the module and the preset-check wiring, then the mutations.

### Wave 2

- [x] `T2` — quality-scan --gate baseline support (AC-1, AC-2, AC-3, AC-4, AC-5, AC-6)
  - Files: plugins/specclaw/bin/specclaw-quality-scan, plugins/specclaw/tests/run-quality-scan-tests.sh
  - Estimate: medium
  - Kind: backend
  - Context: 45000
  - Depends: T1

### Wave 3

- [x] `T3` — Verify docs and version bump to 0.9.25 (AC-7, AC-8)
  - Files: plugins/specclaw/skills/verify/SKILL.md, plugins/specclaw/presets/base.md, .claude-plugin/marketplace.json, plugins/specclaw/.claude-plugin/plugin.json, plugins/specclaw/.codex-plugin/plugin.json, plugins/specclaw-bf/.claude-plugin/plugin.json, plugins/specclaw-bf/.codex-plugin/plugin.json, plugins/specclaw-sync/.claude-plugin/plugin.json, plugins/specclaw-sync/.codex-plugin/plugin.json, plugins/specclaw-extras/.claude-plugin/plugin.json, plugins/specclaw-extras/.codex-plugin/plugin.json, plugins/specclaw-review/.claude-plugin/plugin.json, plugins/specclaw-review/.codex-plugin/plugin.json, plugins/specclaw-fleet/.claude-plugin/plugin.json, plugins/specclaw-fleet/.codex-plugin/plugin.json, plugins/specclaw-dash/.claude-plugin/plugin.json, plugins/specclaw-dash/.codex-plugin/plugin.json
  - Estimate: small
  - Kind: docs
  - Context: 32000
  - Depends: T2

## Status Log
- 2026-12-28 13:08 UTC — T1: pending → complete
- 2026-12-28 13:08 UTC — T2: pending → complete
- 2026-12-28 13:08 UTC — T3: pending → complete
