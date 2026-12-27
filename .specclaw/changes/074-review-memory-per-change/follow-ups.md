# Follow-ups

Deferred by the review loop: minors and pre-existing findings.

- [follow-up] `plugins/specclaw-review/lib/review_memory.py` Whole-store compaction: a base-branch maintenance command that compacts every per-change file and the legacy `findings.jsonl` (size cap and retired/stale decay over the combined store). This change makes `compact` take one named change and refuse a call with none, so nothing compacts another change's file or the legacy file from a change branch. (round 2, coordinator decision)
- [minor B1] `plugins/specclaw-review/lib/review_memory.py:176` Requiring a change is the reviewer's alternative fix, so it is accepted as a class fix for the no-argument case. Two gaps remain, and neither is documented as a limit. (1) The legacy findings.jsonl cannot be compacted by any path, because _file() refuses 'findings' in any case. (2) max_entries and the retired/stale decay now apply per file, not to the combined load(). Many per-change files can together exceed the cap. State both limits in the docs or the spec, or open the follow-up the commit message mentions. (round 3) <!-- fp:345d9f51be02 class:other -->
