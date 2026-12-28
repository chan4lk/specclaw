# Spec: Review memory in one file per change

**Change:** 074-review-memory-per-change
**Created:** 2026-12-27
**Status:** 🟡 Draft

## Overview

Review memory moves from one shared `findings.jsonl` to one file per change, so two change
branches never edit the same file and an open PR no longer conflicts with the base branch each time
another PR merges. Readers keep seeing one entry per fingerprint.

## Requirements

### Functional Requirements

- **FR-1** `put(mem_dir, items, change)` writes only `<mem_dir>/<change>.jsonl`. Every writer (`put`,
  `mark`, `compact`; CLI `learn --apply`/`--reject`, `memory compact`; MCP `memory_put`, `memory_compact`)
  needs a change: with none it refuses with a clear message and writes nothing (review round 5, B1). A fingerprint already in that file is bumped in place (count +1, `last`
  today, files merged, severity raised) as today; a fingerprint only in other files gets a new
  record in this file with count 1. `added`/`bumped`/`total` are computed against the combined
  view, so they read as before.
- **FR-2** `findings.jsonl` and `_repo.jsonl` (written by earlier builds of this change for calls with no change)
  are legacy files: read if present, never written again.
- **FR-3** `load(mem_dir)` reads `findings.jsonl` first, then every other `*.jsonl` in the folder in
  name order. Within one file the last line for a fingerprint wins (a union-merged legacy file can
  hold two versions of one record; the last is the one `put` updated before this change). Across
  files, records with the same `fp` combine into one entry:
  - `count` = sum of counts. Today `count` is the number of `put`s that hit the fingerprint (the
    review loop puts once per change, `review_core.py` "a lesson counts once per change"), so the
    sum over per-change files equals what one shared file would have held.
  - `severity` = worst (blocker > major > minor; ties keep the earliest record's);
  - `files` = sorted union; `first` = earliest; `last` = latest;
  - `rule`, `lesson`, `change` = from the earliest record (by `first`, then file order);
  - `status` and `learn` = newest mark wins: each record that `mark` wrote carries
    `marked: {<key>: <timestamp>}`; for each key the value comes from the record with the newest
    timestamp. A record with no stamp for that key counts as oldest, and only when its value is
    not the default (`status` other than `active`, any `learn`), so a fresh `active` record from a
    new change never undoes a legacy `ruled`.
  - The `marked` field is not shown to readers of a combined entry. An entry with a single record is
    returned exactly as stored.
- **FR-4** `mark(mem_dir, fps, value, key, change)` writes only the change's file. A fingerprint not yet in that file gets a mark stub `{fp, count: 0, key, marked}`;
  stubs add nothing to count, files or dates. Fingerprints with no real record are not loaded. It
  returns the number of distinct known fingerprints it marked; with none it writes nothing. CLI
  `learn --apply`/`--reject` take `--change <c>` and refuse a change with no folder under `.specclaw/changes/`
  (or its archive) before any write, so a misspelt change creates no file (review round 5, B6). MCP `memory_put`
  refuses the same way. The dash's Approve/Reject ask for the change and pass it.
- **FR-5** `compact(mem_dir, root, decay_days, max_entries, change)` prunes the whole store but writes only the
  named change's file. The retired/stale drop and the one `max_entries` cap apply to the combined entries of
  every file, legacy included, in the order the single-file code used (score, then fp). Each dropped fp becomes
  a count-0 tombstone in the change's file, stamped with the drop time (`dropped`). `put` and `mark` stamp what
  they write (`seen`, `marked`). One rule applies everywhere: a record (count, files, dates, status, marks) with
  no stamp newer than its fp's newest tombstone in any file is absent. `load` skips it; `put` and `mark` start it
  fresh (count 1 for a put, a bare mark for a mark) in whatever file they write. So the store is capped
  store-wide, other files are never edited (review rounds 11-12, coordinator decision: tombstones), and a lesson
  recorded or marked again after a drop gives the same result in any file (rounds 13-14). `load` never returns
  the internal stamps. The write is a temp file renamed over the original; on failure the temp file is
  removed and the original is untouched. A change is required and must have a memory file: `compact`, MCP
  `memory_compact` and CLI `memory compact` refuse no change, or a misspelt one, and touch no file (round 5, B6).
- **FR-6** An empty change is refused. A change name that is `.`/`..`, contains `/` or `\`, or is a legacy name
  (`findings`, `_repo`, any case) is refused (`ValueError`), so a caller-supplied name cannot write outside the
  folder or into a legacy file.

- **FR-7** Only a missing file reads as empty. Any other read failure (unreadable, locked, a
  directory) raises, in writers before any save and in readers too: a store that cannot be read is
  reported, never shown or rewritten as empty (review round 1).

Nothing writes a shared memory file: every record, mark and tombstone goes to one change's file. (`learn --apply`
still appends to the shared `learned.md`, a human-approved rules file outside review memory.)

### Non-Functional Requirements

- **NFR-1** Reader output (`load`, `query`, `closest`, `learn`) is identical for an existing
  single-file `findings.jsonl` with no duplicate fingerprints.
- **NFR-2** The guard hook still denies direct access to the folder and its per-change files.
- **NFR-3** Production diff ~60-80 lines; no raised timeouts or caps.

## Acceptance Criteria

- **AC-1** Two branches that each run `put` for their own change touch only their own path under
  the memory folder, the paths differ, and a `git merge` of the two (no `.gitattributes`) is clean;
  `load` on the merge holds both records. (Fails on the old code: both touch `findings.jsonl`.)
- **AC-2** Combine: a fingerprint in the legacy file (count 2, minor, file a, first D1) and in two
  change files (counts 1 and 1, major and minor, files b and c) loads as one entry with count 4,
  severity major, files [a, b, c], earliest first, latest last, rule/lesson/change from the legacy
  record.
- **AC-3** Legacy golden: `load`/`query` on a sample `findings.jsonl` return exactly the stored
  records, and after a `put` for a change the legacy file's bytes are unchanged.
- **AC-4** Mark: `mark` writes only the named change's file; `learn=rejected` and
  `status=ruled` win over the fresh `active` record a later change adds; a later mark with an
  older-stamped record elsewhere loses to the newest; a stub adds no count.
- **AC-5** MCP `memory_put` with a change writes only that change's file.
- **AC-6** Mutation check: the AC-2 assertion fails when the combine takes `max` instead of `sum`
  for count, or drops the newest-mark rule.
- **AC-7** The guard denies `Read` of `.specclaw/review-memory/<change>.jsonl`.
- **AC-8** A change name with `/` or `..`, or `findings`, is refused by `put`.
- **AC-9** The existing specclaw-review suite passes (learn calls now pass `--change`).
- **AC-10** No change: library `put`/`mark`/`compact`, CLI `learn --apply`/`--reject` and MCP `memory_put` refuse with
  a message and write nothing; `_repo` is refused as a name and an existing `_repo.jsonl` is still read. Two
  branches running `learn --reject`/`--apply` for two changes each touch only their change's memory file and
  merge cleanly.
- **AC-11** `memory compact --change <typo>`, `learn --apply/--reject --change <typo>` and MCP `memory_put` with a
  missing change exit non-zero with a clear message and create no file.
- **AC-12** Three files each under `max_entries` whose combined entries exceed it: after `compact`, `load` holds
  `max_entries` entries; a retired lesson in two change files (and one in the legacy file) is absent from
  `load`; every file other than the change's is byte-identical; mutants where `load` ignores tombstones or
  `compact` writes a second file are caught; a failed write leaves no temp file and the change's file unchanged;
  after a drop, a put of the lesson gives the identical fresh entry (count 1, today's dates, new files only,
  status active) in the dropping change's file, a file holding a pre-drop record, and a new file; a `learn`
  reject/apply mark after a drop takes effect in any of those files; `load` output holds no `seen`, `dropped`
  or `marked`; mutants where marks carry no stamp or `put` bumps a pre-tombstone record in place are caught.

## Approach

Decision: per-change files plus combine-on-read in `load` (the only reader path), so no caller
changes except passing an optional change to compact.

| File | Change |
|---|---|
| `plugins/specclaw-review/lib/review_memory.py` | `_file`, `_read`, combining `load`, per-file `save`/`put`/`mark`/`compact` (tombstones), `load` skips tombstoned fps |
| `plugins/specclaw-review/mcp/server.py` | `memory_compact` requires `change` |
| `plugins/specclaw-review/bin/specclaw-review` | `memory compact --change`, `learn --change` |
| `plugins/specclaw-review/lib/review_core.py` | `learn_apply`/`learn_reject` need an existing change |
| `plugins/specclaw-dash/hooks/core/actions.ts`, `hooks/register.tsx` | Approve/Reject take the change |
| `plugins/specclaw-review/tests/run-review-tests.sh` | AC-1..AC-8 cases |
| version files (`plugin.version_files`) | bump to 0.9.24 |
