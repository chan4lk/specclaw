# Review decisions

## Round 3, B7: ready files plus a polling wait with a timeout before the gate opens (declined)

Declined, by the coordinator's decision of 2026-12-29 after the round-3 escalation.
- It adds a timeout to a test, which this project's rules forbid as a way to make a race test work.
- It cannot pass with the fix. Under `claim_guard` only the first racer reaches the shim's gate; the
  other seven wait on the guard's flock(2), not the gate, so "all 8 ready at the gate" never holds and
  the wait could only end in its timeout.

Taken instead (round 4): the shim exits non-zero when it cannot take the gate; the shim marks every
racer that attempts a claim and each round must show 8 attempts; a guard-removed row must show more
than one holder; rows for a stale lock without --force and a dead-pid lock (both must end with none).
The browser-lock case got the same shim exit and attempt check.

## Round 4, B7 again: arrival markers plus a timed wait before the gate, in the control rows (taken without the timeout)

Taken in round 5, without the timeout and without polling:
- A guard-removed control for every starting state that must end with one holder (none, degenerate,
  stale `--force`) and for the browser case, each wanting more than one holder in every round.
- In the controls the gate opens only once all 8 racers reached the claim. Each racer holds an
  exclusive flock(2) on its own arrival file, taken by the harness before the racer starts and
  inherited by it. The shim drops it at the claim. The harness takes each file with LOCK_SH in turn.
  A racer that dies first drops the lock by exiting, and the round fails on its attempt count. No
  wait can hang and none has a timeout.
- The guarded rows keep the fixed start wait. With `claim_guard`, only the winner reaches the claim
  while the rest wait on the guard, so "all 8 arrived" never holds there (the round-3 reason).

## Round 5, B7: the arrival lock is dropped before the exists check (taken)

The shim now drops the arrival lock after the exists check and just before the gate, in both suites,
so "all 8 arrived" means each racer is inside the check-then-mkdir(2) window.

## Round 5, B12: a timeout on the arrival wait (declined), unchecked flock status (taken)

- Timeout declined, by the coordinator's decision of 2026-12-29 (no timeouts in tests). The wait cannot
  hang on the paths this suite runs: the arrival lock lives only on the racer's open file description,
  the racer's processes are the acquire script and its short-lived children (perl, date, hostname, the
  shim), none in the background, so every racer either reaches the window or exits, and exiting drops it.
- Taken: the harness checks the exit status of its gate and arrival `perl` calls. A failed one fails
  the round as `no-gate` (not raced).
