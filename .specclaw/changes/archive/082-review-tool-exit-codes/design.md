# Design: specclaw-review exit codes, Windows backend launch, kept backend reply

**Change:** 082-review-tool-exit-codes

## Approach

- `review_core.verdict`: zero rounds `return 3, …`; end `return (0 if ok else EXIT_BY_STATUS[last["status"]] or 1), line`
  (`clean`/`skipped` map to 0, so a clean-but-not-final verdict still falls to 1). `verdict_at` passes a
  non-zero code through.
- `ReviewError(msg, code=2, raw=None)` carries the unusable reply.
- New `lib/review_backend.py`: `call_backend` moved from `review_core` and now returns the parsed findings:
  `shutil.which` → run the resolved path; non-zero exit → `ReviewError(…, 3, raw)`; `parse_findings`
  failure → the same error with `raw` attached. `redact(text)` (tracker.sh's three patterns) and
  `save_reply(cdir, n, raw)`. It imports `review_core as rc`; `review_core` imports it inside the functions
  that use it (as `review_proof`), so neither module reads the other at load time.
- `run_round`: on a code-3 error with `raw`, `rec["raw_reply"]` = the saved path, relative to the repo.
- `bin/specclaw-review run`: prints `backend reply kept: <path>` after `NOT RUN`; usage text lists the
  verdict codes.

## File Changes

| File | Change |
|------|--------|
| `plugins/specclaw-review/lib/review_backend.py` | new: call_backend (moved), redact, save_reply |
| `plugins/specclaw-review/lib/review_core.py` | verdict codes, ReviewError.raw, call_backend removed, reply path in run_round |
| `plugins/specclaw-review/bin/specclaw-review` | reply path line, verdict codes in usage |
| `plugins/specclaw-review/skills/review/SKILL.md` | verdict exit codes, kept reply |
| `plugins/specclaw-review/tests/run-review-tests.sh` | AC-1..AC-3 rows; call_backend rows import the new module |
| `.specclaw/gate-baseline.json` | review_core.py entry lowered |
| version files | 0.9.34 (0.9.32 planned; 083 took 0.9.33 first) |

## Decisions

- Codes reuse `run`'s (3 not run, 4 escalate): one meaning per code across commands; 2 stays usage error.
- Redaction copies tracker.sh's patterns: plugins install separately, so the shell function cannot be
  imported; the same three patterns keep one policy.
