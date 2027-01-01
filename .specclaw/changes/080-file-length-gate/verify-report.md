# Verification Report: 080-file-length-gate

**Verified:** 2027-01-01
**Model:** Opus 5.5
**Verdict:** PASS

## Acceptance Criteria

- ✅ **AC-1:** `run-file-length-tests.sh` AC-1 rows pass (501-line `src/big.py` exit 1 named with lines 501, 500 lines exit 0, extensionless `#!` script, no final newline, CRLF). Red at c7b5fb3 (`reports/T1.md`).
- ✅ **AC-2:** AC-2 rows pass: tests, CamelCase test, generated, vendored, lockfile, markdown, docs, data, `pr.size_exclude` and git-ignored files at 501 lines exit 0; `file_length_tests: true` fails `tests/t.py`.
- ✅ **AC-3:** AC-3 rows pass: `file_length_max: 300`, `0` off with the stderr line, `--write-baseline` refused when off, `abc` exit 2, no config = 500, `file_length_tests: maybe` exit 2, no git work tree exit 2.
- ✅ **AC-4:** AC-4 rows pass: write, held at recorded length, grow fails with `baseline_lines`, shrink passes, new file fails, newly crossing fails, back under is `stale` and passes.
- ✅ **AC-5:** AC-5 rows pass: `count`, `lines: 0`, `lines: "9"`, `lines`+`count` exit 2 on `specclaw-file-length` and `specclaw-preset-check`; each tool's `--write-baseline` keeps the other's entries.
- ✅ **AC-6:** `specclaw-init` writes `file_length_max: 500`; `bin/specclaw-verify` has no `SIZE_EXCLUDE` and reads `lib/non-production-paths.txt`; `run-size-cap-tests.sh` passes unchanged.
- ✅ **AC-7:** the verify, plan and build SKILLs and references and `presets/base.md` name `specclaw-file-length`; `run-lean-flow-tests.sh` passes (lean SKILLs within 300 words).
- ✅ **AC-8:** one mutation per AC-1..AC-6 (plus the size cap's list), each caught (`reports/T1.md`).
- ✅ **AC-9:** this repo's `specclaw-file-length .` exit 0 (139 files checked, 28 baselined, 0 stale, 0 violations); all 14 `plugin.json` and 7 marketplace entries read 0.9.28; touched suites pass; the CI run on the PR is the full suite.

## Test Results

- WSL Ubuntu LF clone (`C:/Users/Public/specclawfl/run.sh`): `run-file-length-tests.sh` 0, `run-size-cap-tests.sh` 0, `run-preset-check-tests.sh` 0, `run-quality-scan-tests.sh` 0, `run-lean-flow-tests.sh` 0.
- size cap: 324 production lines against origin/main @ 3575e69565 (cap 400); over half the cap, consider splitting.
- NFR-3: `bin/specclaw-verify` (over 500) shrinks 693 → 690 lines; no other touched file is over 500.
- Review: `specclaw-review run --final` round 1 clean 0/0/0 at d4f77481c0; `specclaw-review verdict` exit 0.
- No UI: no screenshots.

## Issues Found

No blocking issues. Minors in `follow-ups.md`.
