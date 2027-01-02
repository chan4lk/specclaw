# Verification Report: 084-verdict-base-merge

**Verified:** 2027-01-02
**Model:** Opus 5.5
**Verdict:** PASS

## Acceptance Criteria

- ✅ **AC-1:** a pure base merge after the final pass gives `verdict` exit 0, with `--head` too, and the verdict line says `(+ base merge, branch diff unchanged)`.
- ✅ **AC-2:** each of these gives exit 1: a conflict resolution that edits a branch file, a hand edit inside a base merge, and a clean base merge that edits another hunk of a branch file. The last case is the byte-identical rule. Round 1 raised it as B1; the owner declined it and decided on 2027-01-02 to keep it. The decision is in review memory.
- ✅ **AC-3:** a merge of a non-base branch (the base plus a records commit) gives exit 1.
- ✅ **AC-4:** a normal code commit after the final pass gives exit 1.
- ✅ **AC-5:** a base merge that re-bumps only the manifest versions gives exit 0. One that changes a manifest description gives exit 1. A branch that changed a manifest beyond its version line, followed by a base merge that re-bumps only the version, gives exit 0 (round 1 B1, part 2).
- ✅ **AC-6:** when the base cannot be resolved, or git fails inside the check, the result is drift with the reason, and there is no exception.
- ✅ **AC-7:** on origin/main 6e62bfb the red run failed 5 of 13 rows (`reports/T2.md`). The green run at 708fe27 passed 15 of 15. The mutations M1–M4 were each caught at 708fe27.
- ✅ **AC-8:** `specclaw-file-length .` exit 0: `review_core.py` has 1201 lines and its baseline was lowered to match; `review_drift.py` has 86 lines. Size: 154 of 400. Every plugin and marketplace version is 0.9.36.

## Test Results

- WSL Ubuntu LF clone at 708fe27 (`C:/Users/Public/s084/`):
  - `run-drift-tests.sh`: exit 0, 15 PASS (`drift-708fe27.log`).
  - `mut.sh`: each of the 4 mutations was caught, exit 1 (`mut-M*.log`):
    - M1 (no diff equality): 5 rows failed.
    - M2 (accept any merge): the AC-3 row failed.
    - M3 (no version strip): both AC-5 exempt rows failed.
    - M4 (an error exempts): both AC-6 rows failed.
  - Full `run-review-tests.sh`: exit 0, 239 PASS, 0 FAIL, in 383 s (`review-suite-708fe27.log`).
- `python plugins/specclaw/bin/specclaw-file-length .`: exit 0.
- `bash plugins/specclaw/bin/specclaw-verify size .specclaw 084-verdict-base-merge`: exit 0, 154 production lines against origin/main @ 6e62bfb2e3 (cap 400).
- Review (Windows, default `claude -p` backend):
  - Round 1: open, 0/1/2. Major B1 was declined with no code change, which the owner decided on 2027-01-02. Two rows pin the declined finding.
  - Round 2 `--final`: NOT RUN, exit 3. The backend's reply held tool-call text and no JSON array. The reply was kept (`review/round-2-reply.json`), and the case is in follow-ups.md.
  - Round 3 `--final`: clean, 0/0/2, at 735dd580db. Both minors are in follow-ups.md.
- CI on the PR runs the drift suite and the full suite.
- No UI, so there are no screenshots.

## Issues Found

No blocking issues. The minors and the NOT RUN backend case are in `follow-ups.md`.
