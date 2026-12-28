# Follow-ups

Deferred by the review loop: minors and pre-existing findings.

- [x] [minor B2] (round 2) addressed in the round-3 fix: a mutation shows the `revert` row already fails without `f in own` (`changed_files(cfg, base)` reads `git log`, which lists b.py), and each variant's check now asserts its other file is in the round's own commits. <!-- fp:49b82fcf5f0c class:other -->
