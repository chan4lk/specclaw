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

Rounds: 3 `--since e319d5d` clean 0/0/1 (proof proven by the recorded WSL run); 4 `--final` NOT RUN (no JSON array,
reply kept); 5 `--final` clean 0/0/4; merged origin/main (083, 0.9.33) at a69aa05 -> version 0.9.34 (coordinator:
next patch above main); 6 `--final` re-confirm clean 0/0/4 at 81b66a8; verdict exit 0. WSL full suite on c364a10:
exit 0, 239 PASS. verify-report PASS, tasks ticked.
Next: push to fork, PR (body: scratchpad pr082.md style as #157), CI green, `gh pr merge --merge`. If origin/main moves
past 0.9.33 first: re-merge, next number up, re-confirm final.
