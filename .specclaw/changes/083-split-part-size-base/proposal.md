# Proposal: Size cap counts a split part against its own base

**Created:** 2027-01-02
**Status:** ✅ Approved

Approved under developer's standing SpecClaw-repo authority (2027-01-01).

## Problem

A big change is shipped as sequential PR parts: part k builds on part k-1's head, and each part must be
≤ `pr.size_cap` production lines against its own base. `specclaw-verify size` (`cmd_size`,
`plugins/specclaw/bin/specclaw-verify`) always counts against the merge-base with `git.base_branch`
(`lib/base-ref.sh` `base_merge_base`). On the BISTEC platform (2027-01-02) part 2 of a split printed 578
lines against main (parts 1 and 2) when it was 273 against part 1's head, so every part after the first
fails verify on size. The only way round it is a config edit per run, which is not allowed.

Later parts' tasks: `specclaw-validate-change … verify` already leaves `[>]` tasks out of the incomplete
count (change 038; `count_incomplete` = total − done − deferred), and `specclaw-parse-tasks` warns when a
`[>]` task has no `Deferred-Reason`. That is enough for a split; it is only undocumented for this use.

## Proposed Solution

- A change declares that it is a split part with one line in its tasks file (`tasks.md`, or `change.md` in
  the lean flow): `Split: part <k> of <N>, base <ref>`, where `<ref>` is the previous part's head (a sha
  or branch). Part 1 needs no line.
- `specclaw-verify size` then counts against that commit and names it:
  `size cap: 273 production lines for part 2 of 3, against <ref> @ <sha> (cap 400)`.
- Fail closed (exit 2, could not count): a Split line that does not parse, k outside 1..N, more than one
  Split line, a base that does not resolve to a commit, or a base that is not an ancestor of HEAD. Never a
  silent fall-back to the base branch.
- The cap and the waiver rule apply unchanged to the part's own diff. No Split line: behaviour as today.
- Later parts' tasks: the existing `[>]` marker with `Deferred-Reason: part <j> of <N>` is the supported
  way; documented, nothing new built.

## Scope

### In Scope
- `plugins/specclaw/bin/specclaw-verify` (`cmd_size`, usage text).
- `plugins/specclaw/tests/run-size-cap-tests.sh` (rows, failing first, with mutations).
- Docs: `references/full/verify.md` (Size cap), `skills/verify/SKILL.md`, `templates/tasks.md`,
  `plugins/specclaw/CLAUDE.md` test table.
- Version bump to 0.9.33 on every plugin and marketplace entry.

### Out of Scope
- Automatic deferral of later parts' tasks (the `[>]` marker covers it).
- PR targeting or stacking in `specclaw-pr`.

## Impact

- **Size:** about 20 production lines plus the version bump.
- **Files affected:** 1 script, 1 test file, 4 docs, version files.
- **Risk:** low; the new path runs only when a change holds a Split line.

## Open Questions

- None.
