# Tasks: the review tool keeps a slashed base branch whole

**Change:** 085-review-base-branch-name
**Created:** 2027-01-02
**Total Tasks:** 3

## Tasks

### Wave 1

- [ ] `T1` — One base-branch name rule in review_drift.py, base-ref.sh and base.ts; base_ref moves to review_drift.py (AC-1..AC-5)
  - Files: plugins/specclaw-review/lib/review_drift.py, plugins/specclaw-review/lib/review_core.py, plugins/specclaw/lib/base-ref.sh, plugins/specclaw/hooks/core/base.ts, plugins/specclaw/hooks/branch.ts, plugins/specclaw/tests/fixtures/base-branch.tsv, plugins/specclaw-review/tests/run-drift-tests.sh
  - Estimate: small
  - Kind: backend
  - Context: 40000
  - Notes: failing-first rows, red log in reports/T1.md, then the code, then the two mutations per language.

### Wave 2

- [ ] `T2` — Baseline and version (AC-6)
  - Files: .specclaw/gate-baseline.json, .claude-plugin/marketplace.json, plugins/*/.claude-plugin/plugin.json, plugins/*/.codex-plugin/plugin.json
  - Estimate: small
  - Kind: docs
  - Context: 20000
  - Depends: T1

### Wave 3

- [x] `T3` — A CI check that a plugins/ change bumps the version above the base (AC-7; R1's root fix)
  - Files: plugins/specclaw/tests/version-above-base.sh, plugins/specclaw/tests/run-version-above-base-tests.sh, .github/workflows/ci.yml
  - Estimate: small
  - Kind: backend
  - Depends: T2
