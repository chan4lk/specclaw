# Tasks: Fix proof accepts a measured repeat run for a timing fix

**Change:** 081-fix-proof-measured-timing
**Created:** 2027-01-01
**Total Tasks:** 2

## Summary

Test first: measured-proof rows fail on main (no flags, no measured branch), then the new module makes
them pass, with a mutation per AC. Then docs, the baseline and the version bump.

## Tasks

### Wave 1

- [ ] `T1` — Measured proof: record flags, gate checks, move recorded-proof code out of review_core (AC-1, AC-2, AC-3, AC-4, AC-5, AC-6)
  - Files: plugins/specclaw-review/lib/review_proof.py, plugins/specclaw-review/lib/review_core.py, plugins/specclaw-review/bin/specclaw-review, plugins/specclaw-review/tests/run-review-tests.sh
  - Estimate: small
  - Kind: backend
  - Context: 45000
  - Notes: failing-first rows, red run exit code and log in reports/T1.md, then the code, then one mutation per AC.

### Wave 2

- [ ] `T2` — SKILL text, baseline, version bump (AC-7)
  - Files: plugins/specclaw-review/skills/review/SKILL.md, .specclaw/gate-baseline.json, .claude-plugin/marketplace.json, plugins/*/.claude-plugin/plugin.json, plugins/*/.codex-plugin/plugin.json
  - Estimate: small
  - Kind: docs
  - Context: 30000
  - Depends: T1
