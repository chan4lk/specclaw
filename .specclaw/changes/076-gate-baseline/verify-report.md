# Verify Report: 076-gate-baseline

**Verdict:** PASS

Verified at f1e199a (code head b080d19; later commits are review records only). Base: upstream main 15d7cf9.

- AC-1: pass — a violation not in the baseline fails both tools (exit 1), with the others baselined: suite rows in run-preset-check-tests.sh and run-quality-scan-tests.sh. Dogfood: a baseline written from main's tree, applied to this tree at c3884e3, gave preset-check exit 1 with one new violation (lib/gate_baseline.py, 99 lines > 80). Mutation `baseline_all` is caught by both suites (reports/T1.md).
- AC-2: pass — after `--write-baseline` both tools exit 0, the violations are under `baseline.baselined`, and moved code stays baselined (suite rows; keys hold no line numbers). Dogfood at 81b97f9: exit 0, 0 new, 131 baselined, 0 stale.
- AC-3: pass — an entry that no longer occurs is listed in `baseline.stale` with exit 0 (suite rows; mutation `stale_empty` caught).
- AC-4: pass — invalid JSON, a wrong version, a malformed entry and a repeated key give exit 2 and a message on both tools; `--write-baseline` leaves the file unchanged (suite rows; mutations `parse_allow` and `write_ignores` caught).
- AC-5: pass — with no baseline file the output keys and exit codes match main. The no-baseline rows pass in both suites. Repo-wide preset-check gives the same 131 violations as main; quality-scan `--gate` fails with the same 4 high functions as main.
- AC-6: pass — 4 mutations of lib/gate_baseline.py, one per AC-1 to AC-4, each caught by both suites (reports/T1.md).
- AC-7: pass — at the code head, run-preset-check-tests.sh, run-quality-scan-tests.sh, run-lean-flow-tests.sh and run-shellcheck-gate-tests.sh (22 passed) all exit 0. shellcheck-gate.sh output (shellcheck 0.9.0) is byte-identical to main's: same 207 lines with main's own SC2034/SC2064/SC2155 findings, and the same exit code. Full CI equivalent (ci.sh): main has finished all 64 steps. Head has finished 29 so far, at 72c2f2f; the only code change after that is a SKILL line plus a test row, and both touched suites were re-run green at b080d19. All 29 match main step for step. The only failing step so far, run-azdo-issue-optin-tests.sh, fails on main too (known flaky curl stub). Main's other failures: run-fleet-tests.sh (1800 s timeout, known) and run-task-review-tests.sh (`T9 task_review exists in the template`, main's own). The head CI was still running when this report was written; the PR records the final comparison.
- AC-8: pass — all 14 plugin manifests (7 plugins, .claude-plugin and .codex-plugin) and all 7 marketplace entries are at 0.9.25.

## Fixes made during verify
- The repo-wide preset-check found one new violation from this change: lib/gate_baseline.py was 99 lines against the 80-line `max_lines`. The fix splits by responsibility: the library (load, split, write) stays in gate_baseline.py (75 lines), and the apply/write CLI that quality-scan runs moves to lib/gate_baseline_cli.py (81b97f9). Red/green proof is the dogfood run above.
- FR-8: the lean verify SKILL now names `baseline.baselined`/`stale`. A new test row failed before the edit and passes after it, and the SKILL stays at 299 words (b080d19).

## Commands
- `specclaw-validate-change .specclaw 076-gate-baseline verify` → 0
- `specclaw-verify size .specclaw 076-gate-baseline` → 0: `size cap: 245 production lines against origin/main @ 15d7cf939b (cap 400); over half the cap, consider splitting.`
- `specclaw-preset-check .` → 1 (131 violations, all present on main; no baseline is committed for this repo, which is out of scope)
- `specclaw-quality-scan . --gate` → 1 (4 high functions, the same as main)
- `specclaw-verify collect` → 0; `specclaw-verify-context` → 0
- No __pycache__ or .pyc files under plugins/ after the suites ran (NFR-2).
- Screenshots: none. The change has no UI.

**Local review:** Review: CLEAN (+ records-only commits) — 6 rounds, final pass c172e52024, models sonnet/opus; last round 0/0/0 b/M/m (verdict rc=0)
**Code Review:** APPROVED_WITH_NOTES — 1 finding: 0 BLOCK, 0 WARN, 1 NOTE
