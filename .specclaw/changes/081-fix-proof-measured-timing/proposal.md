# Proposal: Fix proof accepts a measured repeat run for a timing fix

**Created:** 2027-01-01
**Status:** ✅ Approved

Approved under developer's standing SpecClaw-repo authority (2027-01-01).

## Problem

`fix_proof()` in `plugins/specclaw-review/lib/review_core.py` proves a fix with one run: the changed
tests fail on the pre-fix code and pass on HEAD. A test-only fix to a timing-flaky test can never meet
that. The flaky test passes on a quiet machine, so a single run at the pre-fix commit passes and the
proof is `failed` ("the changed tests pass on …"). `with_recorded_proof()` never overrides `failed`,
and a run recorded elsewhere counts only when its `failed_on` is exactly the proof's `against` commit.

Seen on bistec-agent-platform changes 553 and 559; both needed owner waivers. 553's `round-4.json`
checked the proof against base `51af469c`, the round-1 head, where the flaky test passes when the
machine is quiet. The evidence the gate could not accept:

- `failed_on` `9cac5a13` (main at the fork point): 8/50 runs failed under 48 CPU hogs
- `passed_on` `9f57d4b1` (the fix): 50/50 passed under all three loads
- mutation: 50/50 red

"Fails before, passes after" for a timing fix is a rate, not one run.

## Proposed Solution

A **measured proof**: a recorded run elsewhere that also states its load and its counts. Not a waiver
and not a warn switch; a committed line in `review/proof.jsonl` the gate checks.

- `specclaw-review proof` takes `--runs N --load <text> --failures-before K --failures-after M`
  (all four, or none) and an optional `--mutation <text>`, next to the existing `--failed-on`,
  `--passed-on`, `--tests` and `--command`. It refuses a record the gate would reject, and says why.
- The gate accepts a measured record for a `failed` or `not_proven` proof only when:
  - `runs` is a whole number ≥ `review.proof_min_runs` (default 50);
  - `failures_before` is 1..runs under the stated load, and `failures_after` is 0 (N/N passed);
  - `load` and `commands` are non-empty and `tests` covers the proof's tests;
  - `failed_on` and `passed_on` resolve to commits; `failed_on` is the pre-fix commit or one of its
    ancestors (main at the fork point qualifies; it need not be the round-1 head) and an ancestor of
    `passed_on`;
  - `passed_on` is HEAD, or only records follow it (the rule a run recorded elsewhere already meets), so
    the tests and the code they ran on are what HEAD holds.
- Fail closed: otherwise the proof keeps its status, and its reason ends with
  `measured proof rejected: <the first check that failed>`.
- The single-run proof and the ordinary recorded run are unchanged.

`review_core.py` is over the file-length limit and baselined at 1286 lines, so it may not grow. The
recorded-proof code (`recorded_proofs`, `record_proof`, `with_recorded_proof`) moves to a new
`lib/review_proof.py` beside the measured check; `review_core.py` shrinks.

## Scope

### In Scope
- `plugins/specclaw-review/lib/review_proof.py` (new: the moved recorded-proof code + the measured check).
- `plugins/specclaw-review/lib/review_core.py` (the moved code leaves; `run_round` calls the new module).
- `plugins/specclaw-review/bin/specclaw-review` (`proof` flags).
- `plugins/specclaw-review/skills/review/SKILL.md` (the measured proof and `proof_min_runs`).
- Tests in `plugins/specclaw-review/tests/run-review-tests.sh`, failing first, one mutation per AC.
- Version bump on every plugin and the marketplace.

### Out of Scope
- Running the repeat runs or generating load: the developer runs them where the load exists.
- Any change to the single-run proof, `timeout_seconds` or the fix_proof modes.

## Impact

- **Size:** bounded (one new module, about 200 production lines with the move and the version bump)
- **Files affected:** 5 plus version files
- **Complexity:** small
- **Risk:** low — a measured record only turns `failed`/`not_proven` into `proven` when every check
  holds; all other paths are untouched.

## Open Questions

- None.
