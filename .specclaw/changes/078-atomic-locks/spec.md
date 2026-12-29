# Spec: Change and browser locks stay exclusive under racing acquires

**Change:** 078-atomic-locks
**Created:** 2026-12-29
**Status:** 🟡 Draft

## Overview

`specclaw-change-lock` and `specclaw-browser-lock` claim with `mkdir`. uutils `mkdir` 0.10.0
(Ubuntu 26.04) is not an atomic test-and-set. The change lock also writes `meta.json` in a second
step, and a racer that sees `.lock` without it reclaims the lock as "degenerate". Both locks can
grant the same lock to two acquirers. This change makes each acquire one atomic step under a kernel
`flock(2)`.

## Requirements

### Functional Requirements

- **FR-1** `specclaw-change-lock acquire` takes an exclusive `flock(2)` on the change folder,
  `changes/<change>/`, before it checks for an existing lock. It holds the lock through the claim
  and the `meta.json` write. The lock is held on fd 9 and ends when the process exits.
- **FR-2** `specclaw-browser-lock acquire` takes an exclusive `flock(2)` on the pool directory
  `.locks/playwright` for each pass over the slots. It drops the lock after it claims a slot and
  writes `pid`, and before each poll sleep.
- **FR-3** Both `release` subcommands take the same lock before they remove the lock or slot. If the
  lock cannot be taken, they remove it anyway. Release stays idempotent and exits 0.
- **FR-4** The lock is taken with `perl`'s `flock` on the shell's fd 9. No `flock(1)`, no
  `python3`.
- **FR-5** Fail closed. If the change lock cannot take its guard, `acquire` prints an `ERROR:`
  line that names the reason and exits 1. If the browser lock cannot take its guard, `acquire`
  warns, prints `none` and exits 0. That is its existing fail-open path, and no slot is claimed.
  Neither lock falls back to a plain `mkdir`.
- **FR-6** Each lock's suite has a stress case with 8 acquirers per round. Both run their racers
  with a `mkdir` shim that behaves as uutils 0.10.0 does (exists check, then mkdir(2), EEXIST on a
  directory counts as success) and waits on a `flock(2)` start gate between the check and mkdir(2),
  so the racers that reach the claim are inside that window together. A plain race hits the window
  in a few rounds per hundred, because racer start jitter is milliseconds and the window is
  microseconds. The shim exits non-zero when it cannot take the gate, and marks each racer that
  attempts a claim: every round must show 8 attempts. The browser case must end every round with
  exactly one `slot-1`. The change-lock case runs rows: no lock, a degenerate lock (`.lock`
  without `meta.json`) and a stale lock with `--force` must end with exactly one `acquire`
  exiting 0; a stale lock without `--force` and a dead-pid lock with a fresh timestamp must end
  with none. Controls: the none, degenerate and stale `--force` rows, and the browser case, run
  again with `claim_guard` removed and must end with more than one holder in every round. In a
  control the gate opens only once all 8 racers reached the claim: each holds a `flock(2)` on its
  own arrival file that the shim drops at the claim (or exiting drops), and the harness takes each
  in turn. No wait in either case has a timeout.

### Non-Functional Requirements

- **NFR-1** Nothing else changes: the lock layout (`.lock/meta.json`, `slot-<i>/pid`), stale
  detection, `--force`, messages, exit codes, timeouts. No timeout is raised. No retry or sleep is
  added to product code.
- **NFR-2** Portable to macOS bash 3.2, Linux, and Git Bash on Windows.

## Acceptance Criteria

- **AC-1** On WSL Ubuntu 26.04, with uutils `mkdir` and with GNU `mkdir`, the reproduction
  (100 rounds, 8 racers) shows 0 rounds with more than one holder for both locks. Before the fix:
  change lock 99/100 (uutils) and 99/100 (GNU), browser lock 24/100 (uutils) and 0/100 (GNU).
- **AC-2** Both stress cases pass with the fix. With the scripts reverted to `origin/main` (plain
  `mkdir`), both fail on every run on Ubuntu 26.04.
- **AC-3** `run-change-lock-tests.sh`, `run-memory-parallelism-tests.sh` and
  `run-long-orchestration-tests.sh` pass, on WSL Ubuntu 26.04 and on Git Bash.
- **AC-4** With `perl` hidden from `PATH`, change-lock `acquire` exits 1 with the guard error and
  leaves no `.lock`. Browser-lock `acquire` prints `none` and leaves no slot.
- **AC-5** All plugin manifests and `marketplace.json` read 0.9.27.

## Edge Cases

- A process that dies while it holds the guard: the kernel closes fd 9 and frees the guard.
- A caller that sources `specclaw-browser-lock`: the guard is dropped on every return path, so the
  caller's shell keeps no lock after `acquire`.
- A child that outlives the critical section would keep fd 9, and the guard with it. None does: the
  only children are `date`, `hostname`, `cat` and `perl`.
- NFS: Linux emulates `flock` with POSIX locks, which may refuse `LOCK_EX` on a read-only fd. The
  change lock then refuses (fail closed). Recorded as a follow-up.

## Approach

One guard function in each script: `exec 9<"$dir"` followed by perl
`flock(fd 9, LOCK_EX)`. Every acquire and release runs under it, so the existence check, the
stale or degenerate clear, the `mkdir` and the owner-file write run as one step. A non-atomic
`mkdir` is then harmless, and the existing layout and messages stay as they are.

File map:
- `plugins/specclaw/bin/specclaw-change-lock`: guard on acquire and release (FR-1, FR-3..5)
- `plugins/specclaw/bin/specclaw-browser-lock`: guard per acquire pass and on release (FR-2..5)
- `plugins/specclaw/tests/run-change-lock-tests.sh`, `plugins/specclaw/tests/run-memory-parallelism-tests.sh`: stress cases (FR-6)
- `.claude-plugin/marketplace.json`, `plugins/*/.claude-plugin/plugin.json`, `plugins/*/.codex-plugin/plugin.json`: 0.9.27 (AC-5)
