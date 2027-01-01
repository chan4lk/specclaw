# Tasks: Size cap counts a split part against its own base

**Change:** 083-split-part-size-base
**Created:** 2027-01-02
**Total Tasks:** 2

## Summary

Rows first (red on main: no Split branch), then the `cmd_size` branch, mutations; then docs and the bump.

## Tasks

### Wave 1

- [ ] `T1` — Split line in `specclaw-verify size` (AC-1, AC-2, AC-3, AC-4)
  - Files: plugins/specclaw/bin/specclaw-verify, plugins/specclaw/tests/run-size-cap-tests.sh
  - Estimate: small
  - Kind: backend
  - Context: 30000
  - Notes: red run exit code and output in reports/T1.md, then the code, then one mutation per AC.

### Wave 2

- [ ] `T2` — Docs and version bump (AC-5)
  - Files: plugins/specclaw/references/full/verify.md, plugins/specclaw/skills/verify/SKILL.md, plugins/specclaw/templates/tasks.md, plugins/specclaw/CLAUDE.md, .claude-plugin/marketplace.json, plugins/*/.claude-plugin/plugin.json, plugins/*/.codex-plugin/plugin.json
  - Estimate: small
  - Kind: docs
  - Context: 20000
  - Depends: T1
