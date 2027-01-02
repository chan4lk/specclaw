# Spec: Size cap counts a split part against its own base

**Change:** 083-split-part-size-base
**Created:** 2027-01-02
**Status:** 🟡 Draft

## Overview

A sequential split part is measured against the previous part's head, declared in the change's tasks
file, so each part's own diff meets the size cap without a config edit.

## Step 0: the code today

- `bin/specclaw-verify` `cmd_size` (548-612): sources `lib/base-ref.sh`, `base_merge_base` gives the
  merge-base with `origin/<git.base_branch>` or `<git.base_branch>`; numstat against it; exit 1 over the
  cap without a `Size waiver:` line; exit 2 when it cannot count.
- `bin/specclaw-validate-change` `count_incomplete` (187-194): `[>]` tasks are not incomplete, so the
  verify gate passes with later parts' tasks deferred. `bin/specclaw-parse-tasks` warns on a `[>]` task
  with no `Deferred-Reason` (144, 306).

## Requirements

- **FR-1** A Split line is a line of `tasks.md` or `change.md` in the change folder that starts, at column
  0, with an optional `- `/`* ` bullet and `Split:` (bold allowed on the label or the colon, as the waiver
  line). Its full form is `Split: part <k> of <N>, base <ref>`, nothing after the ref but spaces.
- **FR-2** With one well-formed Split line, `size` counts production lines against the commit `<ref>`
  resolves to, and its line reads `<n> production lines for part <k> of <N>, against <ref> @ <sha10>`.
- **FR-3** Exit 2 (not counted), with a line naming the cause, when: the Split line does not parse; k is 0
  or greater than N; there is more than one Split line; `<ref>` does not resolve to a commit; `<ref>` is
  not an ancestor of HEAD. The base branch is never used in its place.
- **FR-4** The cap, the half-cap note and the waiver rule apply to the part's own count.
- **FR-5** No Split line: output and exit codes as before.
- **FR-6** Docs name the Split line and the `[>]` marker with `Deferred-Reason: part <j> of <N>` for later
  parts' tasks.

## Acceptance Criteria

- **AC-1** Part 2 with 3 lines over part 1's 5 and cap 6: exit 0, `3 production lines for part 2 of 2`,
  the base named; the same repo with no Split line: exit 1, 8 lines. A branch-name base and a lean
  `change.md` Split line work the same.
- **AC-2** Part 2 with 7 lines of its own and cap 6: exit 1 (the cap applies to the part).
- **AC-3** Exit 2 with the cause for: an unresolvable base, a base not an ancestor of HEAD, a malformed
  Split line, part 0, part 3 of 2, two Split lines.
- **AC-4** One mutation per AC-1..AC-3 is caught by the suite (`reports/T1.md`).
- **AC-5** Docs updated; `specclaw-file-length .` exit 0; size cap ≤ 400; every plugin and marketplace
  version 0.9.33.

## Edge Cases

- The base equal to HEAD: an ancestor, 0 lines.
- A base that is the base branch's tip while HEAD forked earlier: not an ancestor, exit 2 (part 1 needs no
  Split line).

## Gaps

- **Tests run in Windows Git Bash only (environmental).** WSL was held for changes 079 and 082 (laptop overload, coordinator 2027-01-02), so the red run used the whole `run-size-cap-tests.sh` in Git Bash and the green run and mutations its 083 section (`C:/Users/Public/s083/size083.sh`). The review needed no fix proof (no `--since` round). CI runs the whole file on Linux.
