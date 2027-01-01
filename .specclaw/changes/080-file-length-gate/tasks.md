# Tasks: File length limit, enforced by default

**Change:** 080-file-length-gate
**Created:** 2027-01-01
**Total Tasks:** 3

## Summary

Test first: the rows fail on main (no gate, no shared list), then the gate, the baseline support and the
shared list make them pass, with a mutation per AC. Then the config template, the guidance, CI, this
repo's baseline and the version bump.

## Tasks

### Wave 1

- [ ] `T1` — File length gate, sized baseline entries and the shared path list (AC-1, AC-2, AC-3, AC-4, AC-5, AC-6, AC-8)
  - Files: plugins/specclaw/bin/specclaw-file-length, plugins/specclaw/lib/non-production-paths.txt, plugins/specclaw/lib/gate_baseline.py, plugins/specclaw/bin/specclaw-verify, plugins/specclaw/tests/run-file-length-tests.sh
  - Estimate: medium
  - Kind: backend
  - Context: 59000
  - Notes: failing-first rows, then the code, then one mutation per AC recorded in reports/T1.md.

### Wave 2

- [ ] `T2` — Template, verify guidance, CI, this repo's baseline, version bump (AC-6, AC-7, AC-9)
  - Files: plugins/specclaw/templates/config.yaml, plugins/specclaw/skills/verify/SKILL.md, plugins/specclaw/references/full/verify.md, .github/workflows/ci.yml, .specclaw/gate-baseline.json, plugins/specclaw/tests/run-file-length-tests.sh
  - Estimate: small
  - Kind: docs
  - Context: 57000
  - Depends: T1
  - Notes: the version files are plugin.version_files in .specclaw/config.yaml plus specclaw-fleet and specclaw-dash.

- [ ] `T3` — Plan, build and preset guidance (AC-7)
  - Files: plugins/specclaw/skills/plan/SKILL.md, plugins/specclaw/references/full/plan.md, plugins/specclaw/skills/build/SKILL.md, plugins/specclaw/references/full/build.md, plugins/specclaw/presets/base.md, plugins/specclaw/tests/run-file-length-tests.sh
  - Estimate: small
  - Kind: docs
  - Context: 46000
  - Depends: T1

## Status Log
