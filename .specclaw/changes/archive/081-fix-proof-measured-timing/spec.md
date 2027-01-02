# Spec: Fix proof accepts a measured repeat run for a timing fix

**Change:** 081-fix-proof-measured-timing
**Created:** 2027-01-01
**Status:** 🟡 Draft

## Overview

A timing-flaky test fails at a rate, not on every run, so the single-run fix proof cannot show "fails
before, passes after" for a test-only timing fix: the one run at the pre-fix commit passes on a quiet
machine and the proof is `failed`, which nothing overrides. A measured proof records N repeat runs under a
stated load at both commits; the gate checks it and accepts it in place of the single run.

## Step 0: the code today

- `lib/review_core.py` `fix_proof()` (764-822): one run at HEAD, one at `against`; a pass at `against` is
  `failed`.
- `with_recorded_proof()` (863-877): returns early unless `not_proven`; a record counts only when
  `failed_on == proof["against"]` and `_final_pass_drift(passed_on)` holds.
- `record_proof()` (846-860) and `bin/specclaw-review` `proof` (48-53, 107-110): `--failed-on`,
  `--passed-on`, `--tests`, `--command`; refuses `failed_on` not an ancestor of `passed_on`.
- `review_core.py` is 1286 lines, baselined at 1286 in `.specclaw/gate-baseline.json`: it may not grow.

## Requirements

### Functional Requirements

- **FR-1** `specclaw-review proof` takes `--runs N --load TEXT --failures-before K --failures-after M`,
  all four or none, and `--mutation TEXT --mutation-failures K` only with them. With them the line in
  `review/proof.jsonl` also holds `runs`, `load` (stripped), `failures_before`, `failures_after` and, if
  given, `mutation` and `mutation_failures`.
- **FR-2** A record holding any of `runs`, `load`, `failures_before`, `failures_after` is measured. The
  gate accepts it, for a `failed` or `not_proven` proof with tests, only when all hold, checked in this
  order, the first that fails being the reason:
  1. `runs`, `failures_before`, `failures_after` are whole numbers (JSON integers, not booleans);
  2. `review.proof_min_runs` (default 50) is a whole number ≥ 1, and `runs` ≥ it;
  3. 1 ≤ `failures_before` ≤ `runs`;
  4. `failures_after` is 0;
  5. `load` is a non-empty string; `commands` and `tests` are non-empty lists; a record holding
     `mutation` or `mutation_failures` has a non-empty `mutation` and `mutation_failures` equal to `runs`
     (the fix's test red every run with the guarded code broken);
  6. `failed_on` and `passed_on` resolve to commits here;
  7. `tests` covers every test of the proof;
  8. every recorded test exists at `failed_on` (a run of a missing file fails on the file, not on the
     timing; review round 2, B6), and when a recorded test's content differs between `failed_on` and
     `passed_on`, the record holds a mutation (the runs before ran the old test; only the mutation shows the
     fix's test catches the break; review round 3, B1, coordinator decision 2027-01-01);
  9. `failed_on` is the proof's pre-fix commit (`base`) or an ancestor of it;
  10. `failed_on` is an ancestor of `passed_on` and not the same commit;
  11. `passed_on` is in HEAD's history and only records follow it (`_final_pass_drift`).
- **FR-3** Accepted: status `proven`, `recorded` the entry, `here` the reason the proof had here, and a
  reason naming the load, both counts, both commits, the commands and the mutation when given.
- **FR-4** Rejected: the proof keeps its status; its reason ends with `; measured proof rejected: <why>`
  for the newest measured record. The finding stays carried in `block` mode.
- **FR-5** `proof` refuses (exit 2, nothing written) a measured record that fails checks 1-5, 8 or 10, with
  the same reason.
- **FR-6** The single-run proof and the ordinary recorded run behave as before; an ordinary record never
  overrides `failed`.

### Non-Functional Requirements

- **NFR-1** `review_core.py` does not grow: the recorded-proof code moves to `lib/review_proof.py`.
- **NFR-2** `specclaw-file-length .` exits 0; production diff ≤ 400 lines (size cap, no waiver).
- **NFR-3** Python stdlib only; one new config key, `review.proof_min_runs`.

## Acceptance Criteria

- **AC-1** A test-only timing fix whose test passes on the pre-fix commit here (`failed`): a measured record
  with `failed_on` the merge-base (not the round-1 head), 8/50 failures, 0/50 after, closes the major in
  the next `--since` round (`proven`, reason names `measured`, `8/50`, `50/50` and the load) and in a final
  pass right after a failed round; the verdict is then clean. A `not_proven` proof (tests cannot run here)
  is closed the same way.
- **AC-2** Fail closed: a hand-written record with runs 49, failures_before 0, failures_after 1, runs
  `"fifty"`, no load, an unresolvable `failed_on`, tests that miss the proof's, a test absent at `failed_on`, `failed_on` after
  the pre-fix commit, or a code change after `passed_on` leaves the proof at its status, with
  `measured proof rejected:` and the specific reason, and the major carried.
- **AC-3** `review.proof_min_runs: 10` accepts 10 runs; `0` and `abc` reject with a reason naming the key.
- **AC-4** `proof` refuses runs below the minimum, failures_before 0, failures_after 1, a test absent at
  `--failed-on`, a partial flag set and `--mutation` alone (exit 2, no `proof.jsonl` line); a good measured record is written and its
  summary printed.
- **AC-5** The existing fix-proof rows pass unchanged (single run, ordinary recorded run, failed never
  overridden by an ordinary record).
- **AC-6** One mutation per AC-1..AC-5 is caught by the suite (`reports/T1.md`).
- **AC-8** A changed test with no mutation, an empty mutation and a mutation red on 49 of 50 runs are
  rejected by the gate and refused by `proof`; a test identical at both commits needs no mutation.
- **AC-7** `review_core.py` shorter than 1286 lines and its baseline lowered; `specclaw-file-length .`
  exit 0; size cap ≤ 400; every plugin and marketplace version bumped.

## Edge Cases

- A measured record older than an ordinary one that matches: the newest acceptable record wins.
- A measured record of other tests beside a good one: the good one is accepted (any acceptable record).
- `failed_on` equal to the pre-fix commit is allowed (check 8 is "or an ancestor").

## Gaps

- **Fix proof cannot run in Windows Git Bash (environmental).** The review's own fix proof runs
  `run-review-tests.sh` in a clean worktree; in Windows Git Bash the suite times out (round 4:
  `not proven: the tests timed out at 3754ae01ad`). The proof was run in a WSL Ubuntu LF clone instead
  (`C:/Users/Public/s081/run.sh`): 3754ae0's test file on 4b4944f's code exit 1 (11 failures), on 3754ae0
  exit 0 (233 PASS). It was recorded with `specclaw-review proof` (`review/proof.jsonl`), and the round-5
  final pass accepted it (`proven: recorded run elsewhere`). No timeout was raised and no waiver used.
