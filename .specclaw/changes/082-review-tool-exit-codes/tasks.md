# Tasks: specclaw-review exit codes, Windows backend launch, kept backend reply

**Change:** 082-review-tool-exit-codes
**Created:** 2027-01-02
**Total Tasks:** 2

## Tasks

### Wave 1

- [ ] `T1` — Verdict codes, which-resolved backend, kept redacted reply (AC-1, AC-2, AC-3, AC-4)
  - Files: plugins/specclaw-review/lib/review_backend.py, plugins/specclaw-review/lib/review_core.py, plugins/specclaw-review/bin/specclaw-review, plugins/specclaw-review/tests/run-review-tests.sh
  - Estimate: small
  - Kind: backend
  - Notes: failing-first rows, red log in reports/T1.md, then the code, then one mutation per AC.

### Wave 2

- [ ] `T2` — SKILL text, baseline, version 0.9.32 (AC-5)
  - Files: plugins/specclaw-review/skills/review/SKILL.md, .specclaw/gate-baseline.json, .claude-plugin/marketplace.json, plugins/*/.claude-plugin/plugin.json, plugins/*/.codex-plugin/plugin.json
  - Estimate: small
  - Kind: docs
  - Depends: T1
