# Tasks: specclaw-screenshot works inside container sandboxes

**Change:** 073-screenshot-no-zygote
**Created:** 2026-12-27
**Total Tasks:** 3

## Summary

The script fix and its tests are one task: the tests drive the exact launch call and exit codes the
script produces. The version bump is its own commit.

## Tasks

### Wave 1 — the fix and its proof

- [x] `T1` — Capture through the Node API with --no-zygote; structural exit 3; full log (AC1–AC6)
  - Files: plugins/specclaw/bin/specclaw-screenshot, plugins/specclaw/tests/run-screenshot-tests.sh
  - Estimate: small
  - Kind: backend
  - Context: 36000
  - Notes: Write the suite first and show AC1–AC3 fail on the old script. Fake module lives in
    `$TMP/proj/node_modules/playwright/index.js`, mode set by an env var, launch options written to a
    file. Then run run-screenshot-tests.sh, run-lean-flow-tests.sh and shellcheck on the script.

### Wave 2 — wiring and release

- [x] `T2` — Run the suite in CI and list it in the test table (AC1–AC5)
  - Files: .github/workflows/ci.yml, plugins/specclaw/CLAUDE.md
  - Estimate: small
  - Kind: config
  - Context: 57500
  - Depends: T1
  - Notes: One CI step after "Run lean-flow tests"; one row in the plugin CLAUDE.md suite table.

- [ ] `T3` — Bump the plugin version (AC7)
  - Files: .claude-plugin/marketplace.json, plugins/specclaw/.claude-plugin/plugin.json, plugins/specclaw/.codex-plugin/plugin.json, plugins/specclaw-bf/.claude-plugin/plugin.json, plugins/specclaw-bf/.codex-plugin/plugin.json, plugins/specclaw-dash/.claude-plugin/plugin.json, plugins/specclaw-dash/.codex-plugin/plugin.json, plugins/specclaw-extras/.claude-plugin/plugin.json, plugins/specclaw-extras/.codex-plugin/plugin.json, plugins/specclaw-fleet/.claude-plugin/plugin.json, plugins/specclaw-fleet/.codex-plugin/plugin.json, plugins/specclaw-review/.claude-plugin/plugin.json, plugins/specclaw-review/.codex-plugin/plugin.json, plugins/specclaw-sync/.claude-plugin/plugin.json, plugins/specclaw-sync/.codex-plugin/plugin.json
  - Estimate: small
  - Kind: config
  - Context: 33000
  - Depends: T1, T2
  - Notes: 0.9.21 → 0.9.22 everywhere. Own commit: `chore: bump version to 0.9.22`.

---

## Legend

- `[ ]` Pending
- `[~]` In Progress
- `[x]` Complete
- `[!]` Failed
- `[>]` Deferred
