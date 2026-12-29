# Verification Report: 074-review-memory-per-change

**Verified:** 2026-12-28
**Model:** Opus 5.5
**Verdict:** PASS

## Acceptance Criteria

All from `plugins/specclaw-review/tests/run-review-tests.sh` (change 074 block) at c06ee50, in WSL: rc=0, 191 PASS, 0 FAIL.

- ✅ **AC-1:** two branches each `put` for their own change touch only their own file; the merge is clean. "074 AC-1 each branch touches only its own memory file, and the merge is clean" PASS.
- ✅ **AC-2:** combine rules (sum count, worst severity, file union, dates, earliest record). "074 AC-2/AC-4 combine ..." PASS.
- ✅ **AC-3:** legacy `findings.jsonl` loads exactly as stored and is never written. "074 AC-3 ..." PASS.
- ✅ **AC-4:** newest mark wins, stubs add no count. Same check as AC-2, PASS.
- ✅ **AC-5:** MCP `memory_put` writes only the change's file. "074 AC-5 ..." PASS.
- ✅ **AC-6:** mutants `count=sum(`→`count=max(` and `max(marks,`→`min(marks,` are caught. Both PASS.
- ✅ **AC-7:** the guard denies a per-change memory file. "074 AC-7 ..." PASS.
- ✅ **AC-8:** `a/b`, `a\b`, `..`, `findings`, `Findings` refused by `put` (inside the AC-3 check). PASS.
- ✅ **AC-9:** the whole specclaw-review suite passes: 191/0.
- ✅ **AC-10:** no change → library writers, `learn --apply/--reject`, MCP `memory_put` refuse and write nothing; `_repo` refused, legacy `_repo.jsonl` read; `learn` on two branches merges cleanly. Three checks PASS.
- ✅ **AC-11:** misspelt change refused by `compact`/`learn`/`memory_put`, no file created. PASS.
- ✅ **AC-12:** compact caps the store through `load` and leaves every other file byte-identical; a retired lesson in two files (or legacy) is gone; after a drop a re-record gives the identical fresh entry in the dropping file, a file with a pre-drop record and a new file; `learn` reject/apply marks after a drop take effect wherever they land; `load` holds no `seen`/`dropped`/`marked`; a failed write leaves no temp file. Mutants caught: `load` ignores tombstones, compact writes a second file, mark stamps do not count, `put` bumps a pre-tombstone record in place. Nine checks PASS. The round-14 tests failed on 2fabb68 (count 4 instead of 1; mark lost) before the fix.

## Test Results

- specclaw-review suite (WSL, LF clone): 4fe6662 187/0, 2fabb68 188/0, c06ee50 191/0.
- run-long-orchestration-tests.sh: the earlier single failure is not reproducible. 6/6 runs passed 272/0, three at the branch head and three at main: `C:\Users\Public\sc074\lo-{head,main}-{1,2,3}.log`.
- Dash plugin tests (19) and spec tests (43) passed earlier in the change; neither was touched after.
- specclaw-verify size: 304 production lines against origin/main @ 15d7cf9 (cap 400).
- Versions: all 21 manifests read 0.9.24 (main 0.9.22; #151 takes 0.9.23, 076 takes 0.9.25).

## Review

specclaw-review, 17 rounds. The last three:
- Round 15 (`--since 30a3106`, sonnet, head c06ee50): `clean — 0/0/0`; fix proof proven (the changed test fails on 2fabb68 and passes on HEAD).
- Round 16 (`--final`, opus, head 700f859): `not_run` — the backend gave no JSON array of findings, so no review ran. `claude -p` exits 0 with `Error: Reached max turns (N)` when it runs out of turns, which the tool reports as malformed output (tool follow-up; no cap was raised).
- Round 17 (`--final`, opus, head 65a8de4): `clean — 0/0/1`.

Earlier rounds and their fixes: round 12 (compact rewrote other changes' files) → tombstones, 4fe6662; round 13 (a tombstone hid a re-recorded lesson for good) → 2fabb68; round 14 final (marks discarded and in-place bumps after a drop) → one rule for `load`, `put` and `mark`, c06ee50.

## Issues Found

No blocker or major open. Deferred minors are in `follow-ups.md`, among them: tombstones and pre-drop records are never pruned, so only the loaded view is bounded on disk (rounds 13 and 17); `memory query --change` is accepted and ignored (round 11). Tool follow-ups: an escalated `verdict` exits 0, and a turn-budget stop reads as `not_run` with the raw output discarded.

## Summary

**Passed:** 12/12 criteria
**Failed:** 0/12 criteria
**Verdict:** PASS

size cap: 304 production lines against origin/main @ 15d7cf939b (cap 400)
