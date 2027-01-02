# Design: Size cap counts a split part against its own base

**Change:** 083-split-part-size-base

## Approach

In `cmd_size`, before the base-branch lookup: `grep` the Split label lines of `tasks.md`/`change.md`
(CR stripped). None: the existing `base_merge_base` path. Otherwise one line is required, parsed with a
bash regex; `git rev-parse --verify --quiet <ref>^{commit}` gives the sha; `git merge-base --is-ancestor`
checks it against HEAD. The sha replaces the merge-base in the numstat; `against` gains
`for part k of N, `. Each failure returns 2 with its own line.

## File Changes

| File | Change |
|------|--------|
| `plugins/specclaw/bin/specclaw-verify` | Split line branch in `cmd_size`; usage text |
| `plugins/specclaw/tests/run-size-cap-tests.sh` | AC-1..AC-3 rows |
| `plugins/specclaw/references/full/verify.md`, `skills/verify/SKILL.md`, `templates/tasks.md`, `plugins/specclaw/CLAUDE.md` | docs |
| version files | 0.9.33 |

## Decisions

- The declaration lives in the tasks file: it holds the parts' tasks and changes per part with them; no
  config edit, no new file.
- The base is counted as given, not its merge-base: it must be an ancestor of HEAD, so the two are the
  same commit, and a base that is not an ancestor is a wrong declaration (exit 2), not a number.
- Deferred tasks: `[>]` already passes the verify gate; documenting it beats a second mechanism.
