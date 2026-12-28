# Follow-ups

Deferred by the code review.

- [note] `plugins/specclaw/tests/run-lean-flow-tests.sh:35` The label "AC-4 screenshot exits 3 without npx" is stale: the helper now needs `node`, not `npx`. The check still holds (`PATH="/usr/bin:/bin"` leaves no resolvable Playwright module). Rename it to "without node or Playwright".
