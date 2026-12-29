# Spec: Fleet test claims stay atomic when mkdir is not

**Change:** 077-fleet-test-atomic-claims
**Created:** 2026-12-28
**Status:** 🟡 Draft

## Overview

The fake cluster in the fleet test harness relies on `mkdir` being an atomic test-and-set. uutils
`mkdir` (Ubuntu 26.04, and the CI image `ubuntu-26.04`) is not. Two racing creates can both
succeed, so the AC6 race checks fail now and then on code that is correct. This change makes the
fake API handle one request at a time, as the real API server does, so the race checks are
deterministic.

## Requirements

### Functional Requirements

- **FR-1** The `specclaw-azdo-issue` stub and the `kubectl` stub in `stub_cluster` each take one
  shared exclusive lock before they read or change fake state. They hold it until they exit.
- **FR-2** The lock is `flock(2)` on `"$CALLS.lock"`, opened as fd 9. It is taken through
  `python3`, which needs no `flock(1)` (absent on macOS). The kernel releases it when the stub
  exits.
- **FR-3** If the lock cannot be taken, the stub exits non-zero before it touches state (fails
  closed).
- **FR-4** A fleet case stresses the fake API directly. It runs concurrent pairs of claims of one
  change, and concurrent pairs of `kubectl create` of one Job name. It fails if any pair has other
  than exactly one winner.

### Non-Functional Requirements

- **NFR-1** No product code changes. No assertion is loosened. No timeout, sleep or retry is added.
- **NFR-2** Portable to macOS bash 3.2+: no `flock(1)`, no GNU-only flags.

## Acceptance Criteria

- **AC-1** On Ubuntu 26.04 (uutils `mkdir`), `ac6_codex_serial.sh` passes on every run of a bounded
  loop. Before the fix, the same loop of its race checks fails (4 of 40 runs observed).
- **AC-2** The new stress case passes with the lock. With the lock line removed, it fails on a
  uutils `mkdir` host.
- **AC-3** The race checks still catch a broken product claim. With `claim_change` changed to ignore
  claim exit 3, AC6 "two concurrent dispatches of one change" fails. With `create_job` changed to
  treat AlreadyExists as success, "concurrent codex: exactly one wins" fails.
- **AC-4** The whole fleet suite (`run-fleet-tests.sh`) passes.
- **AC-5** All plugin manifests and `marketplace.json` read 0.9.26.

## Edge Cases

- A stub that dies holding the lock: the kernel closes fd 9 and releases the lock, so no stale lock.
- `kubectl create -f -` reads stdin under the lock. The producer, `render_job`, calls no stub, so it
  cannot deadlock.

## Approach

One shared lock string in `stub_cluster`, put first in both stub bodies, serializes the fake API.
That makes every multi-step stub operation atomic: claim, create (dir, uid, status),
precondition-delete (check, rm), and read. It also leaves every representation (`$CLAIMS/wi-*`,
`$CLAIMS/claim-*/uid`) unchanged, so no other case changes.

File map:
- `plugins/specclaw-fleet/tests/lib/dispatch-env.sh`: the lock (FR-1..3)
- `plugins/specclaw-fleet/tests/cases/ac6_fake_api_atomic.sh`: the stress case (FR-4)
- `.claude-plugin/marketplace.json`, `plugins/*/.claude-plugin/plugin.json`,
  `plugins/*/.codex-plugin/plugin.json`: 0.9.26 (AC-5)
