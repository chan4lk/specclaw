# Handover: 081-fix-proof-measured-timing

State (branch feat/fix-proof-measured-timing, worktree C:\Projects\specclaw-wt\081, from origin/main 1dbbb07):
- Proposal (self-approved, standing authority), spec, design, tasks committed (59faf29).
- T1 failing-first rows (29917f3), build + T2 (SKILL, baseline 1232, versions 0.9.30) at c263435.
- Red/green/mutations and gates: reports/T1.md (suite exit 0; file-length 0; size 277/400).
- Review: round 1 `--final` (Windows Git Bash, default claude backend) was NOT_RUN: "backend output holds no
  JSON array of findings" (review/round-1.json). Not a code finding; the backend call needs fixing/retrying.

Next:
1. Re-run `python3 plugins/specclaw-review/bin/specclaw-review run --change 081-fix-proof-measured-timing --final`
   (from the worktree; if Windows claude output is the issue, try from WSL or check `claude -p` auth). Fix
   blockers/majors with a test each (`--since <head>` round, then `--final`); minors to follow-ups.md.
2. `specclaw-review verdict --change 081-fix-proof-measured-timing` exit 0; write verify-report.md (model on 080's).
3. Before merge: check origin/main version (079 reserves 0.9.29; this branch bumps to 0.9.30 — keep unless main moved past).
4. Push to fork `janithahn`, `gh pr create --repo chan4lk/specclaw --base main --head janithahn:feat/fix-proof-measured-timing`,
   body ends with the Claude Code line; CI green = full suite; `gh pr merge --merge`.
Scripts: C:\Users\Public\s081\{sync,run,mut}.sh (WSL: `MSYS_NO_PATHCONV=1 wsl.exe --distribution Ubuntu bash /mnt/c/Users/Public/s081/run.sh <suite>`).

## 2027-01-01 later: rounds 2-3 (stopped: new major on the last allowed --final)
- Round 1 exit 3 was transient: round 2, same Git Bash + default `claude -p` backend, returned a valid JSON array
  (raw reply saved by C:\Users\Public\s081\diag.py). Review tool keeps no raw reply on exit 3: follow-ups.md.
- Round 2 `--final` (86dd02d): major B6 (measured run on a commit before the test file existed) fixed at a3eadd2
  with `_absent_at` + rows + mutation M6; red/green/mutations in reports/T1.md (227 PASS, 7/7 mutations caught).
- Round 3 `--final` (4b4944f): OPEN 0/1/1. New major B1 (review_proof.py:85): failed_on's test is an older blob
  than passed_on's, so K/N fails of the old test + N/N passes of the new one never show the new test catches
  anything; a test-only weakening is "proven" and overrides `failed`. Reviewer's options: require equal blobs at
  both commits, or overlay passed_on's tests onto failed_on. Neither fits a test-only timing fix (the fix IS a
  test change; the new test on old code passes N/N with unchanged code). Candidate: require `--mutation` (new
  test red N/N with the guarded code broken) for a measured proof whose tests differ between the two commits.
  This is a design decision: needs the coordinator/developer before another round. Verdict exit 1.
- Nothing pushed; no PR. origin/main still 1dbbb07 (0.9.28), so 0.9.30 holds.
