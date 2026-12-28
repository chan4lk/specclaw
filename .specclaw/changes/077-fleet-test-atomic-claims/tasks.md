# Tasks: Fleet test claims stay atomic when mkdir is not

**Change:** 077-fleet-test-atomic-claims
**Created:** 2026-12-28
**Total Tasks:** 2

## Summary

Test first: the stress case fails on a uutils `mkdir` host without the lock. Then the lock in
`stub_cluster` makes it and AC6 pass. Then the version bump.

## Tasks

### Wave 1 — the lock and its stress case

- [ ] `T1` — Serialize the fake API in stub_cluster; stress case for concurrent claims and creates (AC-1, AC-2, AC-3, AC-4)
  - Files: plugins/specclaw-fleet/tests/lib/dispatch-env.sh, plugins/specclaw-fleet/tests/cases/ac6_fake_api_atomic.sh
  - Estimate: small
  - Kind: test
  - Context: 33000
  - Notes: stress case first (fails without the lock on Ubuntu 26.04), then the lock string in both stubs. Mutations from AC-3 are run by hand and recorded in the task report, not committed.

### Wave 2 — version

- [x] `T2` — Version bump to 0.9.26 (AC-5)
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
