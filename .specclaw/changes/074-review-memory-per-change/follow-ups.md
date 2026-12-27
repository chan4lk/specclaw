# Follow-ups

Deferred by the review loop: minors and pre-existing findings.

- [follow-up] `plugins/specclaw-review/lib/review_memory.py` Whole-store compaction: a base-branch maintenance command that compacts every per-change file and the legacy `findings.jsonl` (size cap and retired/stale decay over the combined store). This change makes `compact` take one named change and refuse a call with none, so nothing compacts another change's file or the legacy file from a change branch. (round 2, coordinator decision)
