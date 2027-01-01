# Spec: specclaw-review exit codes, Windows backend launch, kept backend reply

**Change:** 082-review-tool-exit-codes
**Created:** 2027-01-02
**Status:** 🟡 Draft

## Requirements

- **FR-1** `specclaw-review verdict --change <c>` exits 0 when clean with a final pass (unchanged); 3 when
  there are no rounds or the last round is `not_run`; 4 when the last round escalated; 1 otherwise.
  `verdict --head` returns the same codes (its extra checks only turn a 0 into 1). The printed line is
  unchanged.
- **FR-2** The backend command is resolved with `shutil.which(argv[0])` and the resolved path is run,
  without a shell. Not found: `ReviewError` code 3, message `backend command not found on PATH: <argv[0]>`.
- **FR-3** When the backend exits non-zero or its stdout holds no JSON array of findings, the round is
  `not_run` (exit 3, as today) and writes `review/round-<n>-reply.json` holding `backend` (argv[0]),
  `exit`, `stdout`, `stderr`; every string is redacted (`sk-ant-…`, JWT-like `eyJ…`, any 40+ run of
  `[A-Za-z0-9+/_-]`, as `tracker.sh`). The round file gets `raw_reply` (repo-relative path) and `run` prints
  `  backend reply kept: <path>` on stderr. The error message's output tail is redacted too.

## Acceptance Criteria

- **AC-1** Escalated verdict exit 4, not_run verdict exit 3, zero-round verdict exit 3, open verdict exit 1,
  clean final verdict exit 0; `verdict --head` on a not_run last round exits 3.
- **AC-2** A backend whose command exists only as `<name>.cmd` on PATH runs (Windows; the row runs under
  Git Bash/MSYS only). On every OS: `call_backend` spawns the `shutil.which` result, and a missing command
  exits 3 naming it.
- **AC-3** A backend that prints prose with a token-like string exits 3; `round-<n>-reply.json` exists
  with backend, exit, stdout and stderr, the token redacted; `run` prints its path; a non-zero backend
  exit writes the file too; the token is not in the round file or the output.
- **AC-4** Each AC-1..AC-3 row fails on 5a2e3cb's code (red log) and passes after; one mutation per AC is
  caught (`reports/T1.md`).
- **AC-5** `specclaw-file-length .` exit 0 with `review_core.py` shorter and its baseline lowered;
  `specclaw-verify size` ≤ 400; every plugin and marketplace version 0.9.32.

## Gaps

(filled at verify)
