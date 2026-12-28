# Proposal: Change and browser locks stay exclusive under racing acquires

**Created:** 2026-12-29
**Status:** ✅ Approved

## Problem

`specclaw-change-lock` and `specclaw-browser-lock` use `mkdir <dir>` as their test-and-set. Two
agents that acquire at the same time can both get the change lock, or both get one browser slot.

There are two causes:

1. **uutils `mkdir` is not atomic.** Ubuntu 26.04 replaces GNU coreutils with uutils coreutils 0.10.0.
   Its `create_single_dir` (`src/uu/mkdir/src/mkdir.rs`, tag 0.10.0, line 342) returns success
   when `mkdir(2)` fails and the path is a directory: `Err(_) if path.is_dir() => ... Ok(())`. It does
   this even without `-p`. The `path.exists()` pre-check at line 198 catches only a directory that
   already existed before the call. A racer that passes the pre-check before the winner's `mkdir(2)` gets
   `EEXIST`, and uutils reports success. Change 077 found the same cause in the fleet test fakes.
2. **The change lock claims in two steps.** `mkdir .lock` comes first, and `meta.json` is written
   after it, following `date` and `hostname`. A racing acquirer that sees `.lock` without
   `meta.json` takes the "degenerate lock" path. It removes `.lock`, makes it again, and wins. This
   happens with GNU `mkdir` too.

Evidence from WSL Ubuntu 26.04. Each round starts N acquirers together from a `flock(2)` gate. There
are 100 rounds per row.

| What races | uutils `mkdir` 0.10.0 | GNU `mkdir` 9.7 |
|---|---|---|
| Two plain `mkdir` of one new dir: both succeed | 16/100 | 0/100 |
| `specclaw-change-lock acquire`, 8 racers: more than one holder | 99/100 | 99/100 |
| `specclaw-browser-lock acquire`, 1 slot, 8 racers: more than one holder | 24/100 | 0/100 |

One change-lock round with 8 racers: 5 exited 0. All five went through
`WARN: existing lock has no meta.json — treating as stale`. One of them then failed to write
`meta.json` because another racer had removed the directory.

## Proposed Solution

Make each acquire one atomic step under a kernel lock. Each acquire takes an exclusive `flock(2)` on
the directory that holds the lock: the change folder for the change lock, the
`.locks/playwright` pool for the browser lock. It holds that lock while it checks, clears stale
state, claims and writes the owner file. Release takes the same lock, so it cannot remove a claim
that is still being written. The lock is held on fd 9. It ends when the guard is dropped or when
the process exits, and the kernel releases it if the process dies, so the guard cannot go stale.

`flock(2)` is called through `perl`. macOS has no `flock(1)`, and Windows Python has no `fcntl`.
`perl` ships with macOS, Debian and Ubuntu (`perl-base`), and Git for Windows. Change 077 used the
same fd-9 approach.

**Fail closed.** The change lock refuses to acquire (exit 1, with a clear message) when the guard
cannot be taken. It never falls back to a plain `mkdir`. The browser lock keeps its fail-open
contract: with no guard it grants no slot. It warns, prints `none`, and exits 0, the same as when
it cannot create its lock directory.

All other behaviour stays as it is: the lock layout (`.lock/meta.json`, `slot-<i>/pid`), stale
detection, `--force`, messages, exit codes and timeouts. No timeout is raised and no retry or sleep
is added.

## Scope

### In Scope
- `plugins/specclaw/bin/specclaw-change-lock`: the guard around acquire and release.
- `plugins/specclaw/bin/specclaw-browser-lock`: the guard around each acquire pass and release.
- A stress case in each lock's suite. It races 8 acquirers per round and asserts exactly one holder.
- Version bump to 0.9.27, after #154's 0.9.26.

### Out of Scope
- Learning L8: the browser lock writes its own short-lived `$$` as the slot owner, so a subprocess
  caller's slot reads as stale once `acquire` exits. That bug is separate and is still pending. The
  stress case sources the script in a subshell, as L8 itself describes, so the owner PID stays alive.
- Repos on NFS. Linux emulates `flock` there with POSIX locks, which may refuse an exclusive lock on
  a read-only directory fd. The change lock would then refuse instead of double-granting. Recorded as
  a follow-up.

## Impact

- **Size:** bounded (spike / bounded / architectural)
- **Files affected:** 4 code/test files + 15 version files (estimated)
- **Complexity:** small (small / medium / large)
- **Risk:** low (low / medium / high)

## Open Questions

None.

---

**To proceed:** Review this proposal and approve to begin planning.
