# Handover: 082-review-tool-exit-codes

Branch fix/review-tool-exit-codes, worktree C:\Projects\specclaw-wt\082, from origin/main 5a2e3cb (0.9.30). Version 0.9.32
(079 takes 0.9.31). Not pushed; no PR.

Done: records (b95e021); failing-first rows (781fc44, red 6/6 in reports/T1-red.log); build + SKILL + baseline 1214 +
versions (2eca13f); green: Git Bash 082 rows 6/6 incl. Windows .cmd row, WSL full run-review-tests.sh exit 0; 4/4 mutations
caught (reports/T1.md); size 155/400; file-length exit 0. Round 1 clean 0/0/2 (b5a87b7). 081 archived (e319d5d).

Round 2 `--final` (e319d5d): OPEN 0/1/2. Major B1 review_backend.py:36: `shutil.which(argv[0])` on a path-like backend
(e.g. `./tools/bk`) resolves against the process cwd, but the backend runs with cwd=cfg.root; before 082 a relative path was
resolved against cfg.root (POSIX subprocess cwd=). Regression when run from a subdirectory.

B1 done: failing-first row 40edaea (Git Bash red: B1 row only FAIL), fix be34ab5 (path-like name joined to cfg.root,
bare name on PATH), green 7/7 Git Bash, mutation M4-B1 caught (Git Bash, exit 1). Size 157/400, file-length exit 0.
WSL red for B1 not recorded: WSL timed out (WSAETIMEDOUT) under laptop load; coordinator paused WSL work (079 priority).

Next (hold until the coordinator clears load/WSL):
4. `--since e319d5d` round, then the ONE remaining `--final` (a new major there: stop and report, no merge).
   Minors B4/B12 (round 2) are in follow-ups.md.
5. WSL full suite once (C:/Users/Public/s082/run.sh <sha> plugins/specclaw-review/tests/run-review-tests.sh; clone ~/s082
   exists), spec.md Gaps entry for the WSL run (as 081), verify-report.md, tasks.md checkboxes, verdict exit 0.
6. If origin/main moved (079), merge it; push to fork `janithahn`; PR as #157; CI green; `gh pr merge --merge`.
Scripts: C:\Users\Public\s082\{only082,run,mut,red-b1}.sh, mut.py (M4-B1 added; MUTS env picks ids), repro1.sh.
