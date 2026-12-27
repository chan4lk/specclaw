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

- **FR-1** `put(mem_dir, items, change)` writes only `<mem_dir>/<change>.jsonl`; with no change,
  `<mem_dir>/_repo.jsonl`. A fingerprint already in that file is bumped in place (count +1, `last`
  today, files merged, severity raised) as today; a fingerprint only in other files gets a new
  record in this file with count 1. `added`/`bumped`/`total` are computed against the combined
  view, so they read as before.
- **FR-2** `findings.jsonl` is the legacy file: read, never written again.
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
- **FR-4** `mark(mem_dir, fps, value, key, change)` writes only the change's file (`_repo.jsonl`
  with no change). A fingerprint not yet in that file gets a mark stub `{fp, count: 0, key, marked}`;
  stubs add nothing to count, files or dates. Fingerprints with no real record are not loaded. It
  returns the number of distinct known fingerprints it marked.
- **FR-5** `compact(mem_dir, root, decay_days, max_entries, change)` rewrites only the change's file
  (`_repo` names `_repo.jsonl`). Decision: compact never rewrites another change's file or the
  legacy file; each per-change file is bounded by one change's findings, so per-file compaction is
  enough. A change is required: `compact`, MCP `memory_compact` and CLI `memory compact` refuse a
  call with no change with a clear message and touch no file (`_repo` names the repo-wide file).
  Whole-store compaction, including the legacy file, is a base-branch maintenance follow-up
  (follow-ups.md), not part of this change (review round 2). Until then two limits hold: the legacy
  file is never compacted, and `max_entries` and the decay apply per file, so many per-change files
  can together hold more than `max_entries` (review round 3).
- **FR-6** An empty change means `_repo`. A change name that is `.`/`..`, contains `/` or `\`, or is the legacy name is
  refused (`ValueError`), so a caller-supplied name cannot write outside the folder or into the
  legacy file.

- **FR-7** Only a missing file reads as empty. Any other read failure (unreadable, locked, a
  directory) raises, in writers before any save and in readers too: a store that cannot be read is
  reported, never shown or rewritten as empty (review round 1).

Known limit: `learn --apply`/`--reject` and MCP `memory_put` without a change write the shared
`_repo.jsonl`. These are rare, human-run actions (learn also edits the shared `learned.md`); run them on
the base branch. Per-change records, the ones every review round writes, never share a file.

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
- **AC-4** Mark: `mark` with no change writes only `_repo.jsonl`; `learn=rejected` and
  `status=ruled` win over the fresh `active` record a later change adds; a later mark with an
  older-stamped record elsewhere loses to the newest; a stub adds no count.
- **AC-5** MCP `memory_put` with no change writes `_repo.jsonl`.
- **AC-6** Mutation check: the AC-2 assertion fails when the combine takes `max` instead of `sum`
  for count, or drops the newest-mark rule.
- **AC-7** The guard denies `Read` of `.specclaw/review-memory/<change>.jsonl`.
- **AC-8** A change name with `/` or `..`, or `findings`, is refused by `put`.
- **AC-9** The existing specclaw-review suite passes unchanged.

## Approach

Decision: per-change files plus combine-on-read in `load` (the only reader path), so no caller
changes except passing an optional change to compact.

| File | Change |
|---|---|
| `plugins/specclaw-review/lib/review_memory.py` | `_file`, `_read`, combining `load`, per-file `save`/`put`/`mark`/`compact` |
| `plugins/specclaw-review/mcp/server.py` | `memory_compact` requires `change` |
| `plugins/specclaw-review/bin/specclaw-review` | `memory compact --change` |
| `plugins/specclaw-review/tests/run-review-tests.sh` | AC-1..AC-8 cases |
| version files (`plugin.version_files`) | bump to 0.9.24 |
