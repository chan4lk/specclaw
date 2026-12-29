# Verification Report: 078-atomic-locks

**Verified:** 2026-12-29
**Model:** Opus 5.5
**Verdict:** PASS

## Acceptance Criteria

- ✅ **AC-1:** WSL Ubuntu 26.04, `C:/Users/Public/lk/repro.sh` (100 rounds, 8 racers) on the tree at 0bfef04: uutils `mkdir` 0.10.0: change lock >1 holder 0/100, browser lock 0/100 (plain `mkdir` pairs still raced 1/100 on the host); GNU `mkdir` 9.7: change lock 0/100, browser lock 0/100. 0 rounds with 0 holders in every row. Before the fix: 99/100, 99/100, 24/100, 0/100 (`reports/T1.md`).
- ✅ **AC-2:** both stress cases pass with the fix (43/0, 26/0). On `bbe3f2a` (origin/main) code with the same suites: change-lock rc=1 (none, degenerate, stale --force rows 2-8 holders every round), memory rc=1 (guarded row 2-8 holders) (`review/proof.jsonl`, WSL run `C:/Users/Public/lk/proof12.out`).
- ✅ **AC-3:** at 0bfef04. WSL Ubuntu 26.04: `run-change-lock-tests.sh` 43 passed 0 failed, `run-memory-parallelism-tests.sh` 26/0, `run-long-orchestration-tests.sh` 272/0. Git Bash: change-lock 43/0, memory 26/0; long-orchestration 265 passed 7 failed, and all 7 fail the same way on `bbe3f2a` (origin/main) under Git Bash (264/8 there): edge11 x3 and NFR2 x3 run copies of msys binaries from a bare-PATH shim dir, where they cannot load the msys DLL (exit 127), plus edge16's signal timing. None touches the changed code; on WSL the suite is 272/0.
- ✅ **AC-4:** with `perl` replaced by a failing shim (WSL, `noperl.sh`): change-lock `acquire` rc=1 with `ERROR: change-lock: cannot take the claim guard ...`, no `.lock`; browser-lock `acquire` rc=0, prints `none`, no slot; `release` rc=0.
- ✅ **AC-5:** all 14 `plugin.json` files and the 7 `marketplace.json` entries read 0.9.27.

## Test Results

- WSL Ubuntu 26.04 (clean `git archive` tree of 0bfef04): `C:/Users/Public/lk/verify13.out`, exit 0.
- Git Bash (worktree at 0bfef04): `C:/Users/Public/lk/gitbash13.out`; long-orchestration failure sets, head vs bbe3f2a: `C:/Users/Public/lk/gblo-head.out`, `C:/Users/Public/lk/gblo-base.out`.
- B2/B12 proof (old arrival harness put back): child, grandchild and racer-SIGKILLed rows red, 8/8 arrival locks held, in both suites (`C:/Users/Public/lk/proof11b.out`).
- `build.test_command`, `lint_command`, `build_command`: not configured.
- `specclaw-preset-check .` exit 1 and `specclaw-quality-scan . --gate` exit 1: every violation is in files this change does not touch (`plugins/specclaw-dash/hooks/*`, `plugins/specclaw-review/lib/*`, `plugins/specclaw/lib/budget.py`, ...); they exist on main. The changed lock scripts and suites add none.
- size cap: 99 production lines against origin/main @ bbe3f2a937 (cap 400)
- No UI: no screenshots.

## Issues Found

No blocking issues. Deferred minors in `follow-ups.md` (unbounded guard flock in browser-lock, guard error message, duplicated guard and harness). Owner decision 2026-12-29: no deadline on the arrival flock; codified as repo review rule R4 (`.specclaw/review/rules/no-timeouts.md`).

## Summary

**Passed:** 5/5 criteria
**Failed:** 0/5 criteria
**Verdict:** PASS

**Code Review:** APPROVED — 2 findings: 0 BLOCK, 0 WARN, 2 NOTE
Review: CLEAN (+ records-only commits) — 11 rounds, final pass bf92a1539c, models sonnet/opus; last round 0/0/3 b/M/m
