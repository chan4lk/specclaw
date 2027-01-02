# Proposal: specclaw-review exit codes, Windows backend launch, kept backend reply

**Created:** 2027-01-02
**Status:** ✅ Approved

Approved under developer's standing SpecClaw-repo authority (2027-01-01).

## Problem

Three defects in `plugins/specclaw-review`, each reproduced on 5a2e3cb (v0.9.30):

1. **`verdict` hides NOT_RUN and ESCALATE behind exit 1.** `run` already exits 3 (not run) and 4
   (escalate) (`EXIT_BY_STATUS`, `review_core.py:941`). `verdict` returns `(0 if ok else 1)`
   (`review_core.py:989`) and 1 for zero rounds (`review_core.py:970`), so a `NOT_RUN` or `ESCALATE`
   verdict exits 1 like an ordinary `OPEN`: a wrapper or CI reading the code cannot tell an un-run or
   escalated review from open findings. Reproduced (`C:/Users/Public/s082/repro1.sh`): escalated verdict
   rc=1, not_run verdict rc=1, zero-round verdict rc=1. The "exits 0" reports (074 follow-ups, platform
   backlog 12-28) did not reproduce on the tool: `run` gave 3 and 4, `verdict` gave 1; the 0 came from a
   wrapper (the platform's `verdict2.sh` "always exits 0", backlog line 414).
2. **A bare backend name fails on Windows.** `call_backend` runs `subprocess.run(argv, …)`
   (`review_core.py:567`) with `argv[0]` as written in `review.backend` (e.g. `npx`). Windows
   CreateProcess finds only `.exe`, and npx is `npx.CMD`: `FileNotFoundError: [WinError 2]`, so the round is
   `not_run` (platform backlog 2026-12-29: laptop `--final` rounds not_run). Reproduced with
   `python -c "subprocess.run(['npx','--version'])"` on this laptop; `shutil.which('npx')` gives
   `C:\Program Files\nodejs\npx.CMD`.
3. **Exit 3 keeps no backend reply.** `parse_findings` raises "backend output holds no JSON array of
   findings" (`review_core.py:597`) and `call_backend` raises on a non-zero exit (`:575`) with at most a
   400-character tail; the reply itself is dropped, so a not_run round cannot be diagnosed (081 round 1,
   074 round 16: `claude -p` exits 0 with `Error: Reached max turns`).

## Proposed Solution

1. `verdict` (and `verdict --head`) exits 3 when the last round is `not_run` or there are no rounds, 4 when
   it escalated, 1 for every other not-clean state, 0 unchanged. Same codes as `run`.
2. `call_backend` resolves `argv[0]` with `shutil.which` and runs the resolved path (no `shell=True`). Not
   found: exit 3 with `backend command not found on PATH: <name>`.
3. On a backend reply it cannot use (non-zero exit or no JSON array), the round writes
   `review/round-<n>-reply.json` (backend name, exit code, stdout, stderr), redacted with the fleet
   tracker's patterns (`specclaw-fleet/image/tracker.sh:17`), records its path in the round file and prints
   it. The error tail is redacted the same way.

`review_core.py` is baselined at 1232 lines and may not grow, so `call_backend` moves to a new
`lib/review_backend.py` with the redaction and the reply file.

## Scope

### In Scope
- `plugins/specclaw-review/lib/review_backend.py` (new), `lib/review_core.py`, `bin/specclaw-review`,
  `skills/review/SKILL.md`, `tests/run-review-tests.sh`, `.specclaw/gate-baseline.json`, version files.

### Out of Scope
- Detecting `Reached max turns` as its own status (the kept reply now shows it); timeouts and turn budgets.

## Impact

- **Size:** small (about 120 production lines with the move and the version bump)
- **Risk:** low — every caller of `verdict` tests for non-zero; the MCP `review_verdict` reads `code == 0`.

## Open Questions

- None.
