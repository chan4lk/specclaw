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
