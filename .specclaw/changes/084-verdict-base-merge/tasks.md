# Tasks: verdict exempts a pure base-branch merge after the final pass

**Change:** 084-verdict-base-merge
**Created:** 2027-01-02
**Total Tasks:** 3

## Tasks

### Wave 1

- [x] `T1` — Move the drift check to review_drift.py; review_core keeps a two-line delegate (no behaviour change; AC-9 and 064 rows stay green)
  - Files: plugins/specclaw-review/lib/review_drift.py, plugins/specclaw-review/lib/review_core.py
  - Estimate: small
  - Kind: refactor
  - Context: 54000

### Wave 2

- [x] `T2` — Base-merge exemption (AC-1..AC-7)
  - Files: plugins/specclaw-review/lib/review_drift.py, plugins/specclaw-review/tests/run-drift-tests.sh, .github/workflows/ci.yml
  - Estimate: small
  - Kind: backend
  - Context: 46000
  - Depends: T1
  - Notes: failing-first rows, red log in reports/T2.md, then the code, then the two mutations.

### Wave 3

- [x] `T3` — SKILL text, baseline, version (AC-8)
  - Files: plugins/specclaw-review/skills/review/SKILL.md, .specclaw/gate-baseline.json, .claude-plugin/marketplace.json, plugins/*/.claude-plugin/plugin.json, plugins/*/.codex-plugin/plugin.json
  - Estimate: small
  - Kind: docs
  - Context: 38000
  - Depends: T2
