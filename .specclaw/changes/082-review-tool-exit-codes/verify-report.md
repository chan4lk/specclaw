# Verification Report: 082-review-tool-exit-codes

**Verified:** 2027-01-02
**Model:** Opus 5.5
**Verdict:** PASS

## Acceptance Criteria

- ✅ **AC-1:** `verdict` exits 3 with no rounds, 1 open, 4 escalated, 3 not run, 3 not run with `--head`; clean final 0.
- ✅ **AC-2:** a backend only present as `<name>.cmd` on PATH runs (Git Bash row); `call_backend` spawns the `shutil.which` result with no shell; a missing command exits 3 naming it; a relative backend path at the repo root runs when the review runs from a subfolder (final round 2, B1).
- ✅ **AC-3:** a prose reply with a token exits 3, `round-<n>-reply.json` holds backend, exit, stdout, stderr with the token redacted, `run` prints its path; a non-zero backend exit writes it too; the token is in neither the round file nor the output. Seen live in round 4 (`round-4-reply.json`).
- ✅ **AC-4:** rows red on the old code (781fc44: 6/6 FAIL; B1 row at 40edaea: the only FAIL, Git Bash and WSL), green after; mutations M1–M3b (WSL) and M4-B1 (Git Bash) each caught, exit 1 (`reports/T1.md`).
- ✅ **AC-5:** `specclaw-file-length .` exit 0 (`review_core.py` shorter, baseline lowered); size 157 of 400; every plugin and marketplace version 0.9.34 (origin/main merged at 0.9.33 after 083; coordinator: next patch above main).

## Test Results

- WSL Ubuntu LF clone, full `run-review-tests.sh`:
  - 2eca13f: exit 0.
  - B1 proof (`C:/Users/Public/s082/proof-b1.sh`): 2fab354's test file on e319d5d's code exit 1 (1 failure, the B1 row); 2fab354 exit 0, 239 PASS.
  - After the clean final, on the merged head c364a10 (0.9.34; `C:/Users/Public/s082/run.sh`): exit 0, 239 PASS, 0 FAIL.
- Git Bash, 082 rows (`C:/Users/Public/s082/only082.sh`): B1 red 1 failure at 40edaea, green 7/7 at be34ab5.
- `python plugins/specclaw/bin/specclaw-file-length .`: exit 0.
- `bash plugins/specclaw/bin/specclaw-verify size .specclaw 082-review-tool-exit-codes`: exit 0, 157 production lines against origin/main @ 5a2e3cbdea (cap 400).
- Review (Windows Git Bash, default `claude -p` backend):
  - Round 1 `--since`: clean 0/0/2.
  - Round 2 `--final`: exit 1, major B1 (relative backend path from a subfolder), fixed with a test (owner decision).
  - Round 3 `--since e319d5d`: exit 0, clean 0/0/1. Fix proof proven by the recorded WSL run: the suite does not finish in Git Bash within the timeout (spec.md Gaps).
  - Round 4 `--final`: exit 3, NOT RUN: the backend's stdout held no JSON array (47 KB of tool-call text, exit 0). The reply was kept redacted, the feature working as specified. Re-run in the same environment.
  - Round 5 `--final`: exit 0, clean 0/0/4, at 62349eee87.
  - Merge of origin/main (083, 0.9.33) at a69aa05, version 0.9.34: `verdict` went from exit 0 to exit 1, `(code changed after the final pass)`, because the merge counted as drift (follow-ups.md).
  - Round 6 `--final` (re-confirm after the base merge, coordinator decision (A)): exit 0, clean 0/0/4, at 81b66a8423.
  - `specclaw-review verdict --change 082-review-tool-exit-codes`: exit 0, `Review: CLEAN (+ records-only commits) · 6 rounds, final pass 81b66a8423, models sonnet/opus; last round 0/0/4 b/M/m`.
- CI on the PR runs the full suite.
- No UI: no screenshots.

## Issues Found

No blocking issues. Minors are in `follow-ups.md`.
