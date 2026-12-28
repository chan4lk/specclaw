# Follow-ups

Deferred by the review loop: minors and pre-existing findings.

- [minor B2] `plugins/specclaw/tests/run-quality-scan-tests.sh:123` The variant table has no row for the `duplication` stand-in violation (duplication over its limit with an empty `duplicates` list). It also has no row for a baseline where two clone pairs share the same file pair, so the key has count 2. Both paths are new in this diff and neither is driven through the real scan. (round 1) <!-- fp:03dd16b0f05e class:other -->
- [minor B12] `plugins/specclaw/lib/gate_baseline.py:73` `write()` reads the baseline, then rewrites the whole file through a fixed `<path>.tmp` name with no lock. Two concurrent `--write-baseline` runs (preset-check and quality-scan in parallel) can lose one tool's entries or collide on the same temp file. The documented `&&` chain is sequential, so the risk is limited to parallel use. (round 1) <!-- fp:c62a6519ba0d class:other -->
