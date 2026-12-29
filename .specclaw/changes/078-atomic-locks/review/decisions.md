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

## Round 4, B7 again: arrival markers plus a timed wait before the gate, in the control rows (declined)

Declined for the reasons above: a wait with a timeout in a test is what the round-3 decision ruled out.
Taken instead (round 5), what the finding names as the proof of a real race: a guard-removed control for every starting state
that must end with one holder (none, degenerate, stale `--force`) and for the browser case. Each control
runs the same shim, gate and start wait, and must show more than one holder in every round. Two holders
need two racers inside the window together, so a run where the racers did not overlap fails its control
and the suite fails. No timeout and no polling are needed for that.
