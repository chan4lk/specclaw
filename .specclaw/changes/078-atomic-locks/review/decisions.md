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

## Round 6, B12 again: a timeout on the arrival wait (declined), the inherited fd 8 (answered)

Declined again, by the coordinator's decision of 2026-12-29: no timeouts in tests, and a timeout here
would add a new failure mode on slow hosts (Git Bash racer start-up is seconds) without closing a real
hang.
- The arrival wait is bounded by the racers' own lifetimes, as the suite's existing `wait "${pids7[@]}"`
  already is. A racer that has not arrived blocks on nothing the harness holds: the gate sits after the
  arrival point, and the guard is removed in the controls. So it reaches the window or exits.
- fd 8 is inherited only by the racer's foreground children (the shim, perl, date, hostname), which the
  racer waits for. None runs in the background, so none outlives the racer by more than its own short
  run. A child that hangs would hang the racer's `wait` the same way, with or without the arrival lock.

## B12: fixed at its root cause (2026-12-29), not declined

The owner first accepted the decline of the timeout on 2026-12-29; the coordinator then asked for the
root cause to be fixed instead, with a test, and no timeout and no waiver. Round 7 carried B12 open.

- Root cause: fd 8, the arrival lock, was inherited by every command the racer ran, so a child left
  running after its racer died kept the lock held and the harness's arrival wait could not end.
- Fix, in both suites: `racer7` runs the acquirer with `8>&-`, so only the racer's subshell holds fd 8.
  The shim no longer unlocks an inherited fd 8; it sends its racer USR1 inside the window, and the
  racer's trap closes fd 8. The lock now lives exactly as long as the racer, or until it arrives.
- Test: the leaked-child rows. Each racer's acquirer leaves a `sleep` running and exits before the
  claim; once the racers are gone, every arrival file must take `LOCK_SH|LOCK_NB` at once (a state
  check, not a wait). The control row derives `racer7_inherit` from `racer7` with the `8>&-` removed
  and must see all 8 held.

## Round 8, B12 bounded-wait half: a deadline on the arrival flock (declined, owner decision 2026-12-29)

The fd-leak half is fixed (above) and round 8 accepted its proof. The reviewer still asks for a deadline
on the harness's arrival flock. Declined by owner decision 2026-12-29, no timeout:
- A racer that stays alive and never arrives hangs the suite's existing `wait "${pids7[@]}"` in exactly
  the same way. That hang is already bounded by the outer runner (the CI job or the tool's timeout), so
  a second, arbitrary per-wait deadline adds nothing.
- A deadline would break the project's no-timeouts rule. The rule is now a repo review rule:
  `.specclaw/review/rules/no-timeouts.md` (R4): tests and scripts add no timeouts or deadlines to make a
  wait finish; a finding whose only fix is a new timeout is declined; fix the cause instead.

## Round 8, B2: more leaked-process rows (taken)

Both suites now run four leaked-process rows, each with its fd-inherited control (`racer7_inherit`, the
`8>&-` removed): a child, a grandchild, a child left after the racer was SIGKILLed, and a child left
after the racer arrived (the shim's USR1). On the fix every row sees 0/8 arrival locks held once the
racers are gone and every control 8/8. With the old harness put back (acquirer inherits fd 8, shim
`LOCK_UN`), the child, grandchild and SIGKILLed rows go red (8/8 held) in both suites. The arrived
control reads 0/8 there because the old shim's `LOCK_UN` dropped the lock for every holder.
