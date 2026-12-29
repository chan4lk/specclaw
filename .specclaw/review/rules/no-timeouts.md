## Repo rules: waits in tests and scripts

- **R4 No timeouts to make a wait finish, by owner decision.** Tests and scripts add no timeouts or
  deadlines to make a wait finish; a hang is bounded by the outer runner (the CI job or the tool's
  timeout). A finding whose only fix is a new timeout is declined. Fix the cause (e.g. a leaked fd, a
  missing signal) instead. The owner set this on 2026-12-29 (change 078, review round 8). Still report
  a wait that can hang because of a cause in the code, and name that cause.
