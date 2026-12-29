# Follow-ups

Deferred by the review loop: minors and pre-existing findings.

- [x] [minor B2] (round 2) addressed in the round-3 fix: a mutation shows the `revert` row already fails without `f in own` (`changed_files(cfg, base)` reads `git log`, which lists b.py), and each variant's check now asserts its other file is in the round's own commits. <!-- fp:49b82fcf5f0c class:other -->
- [x] [minor B4] addressed with the #148 merge: the SKILL text and the docstring now name the pre-fix-commit clause. `plugins/specclaw-review/skills/review/SKILL.md:33` The doc and the `fix_proof` docstring say a test counts only if it is in the change's own diff against the merge-base. The code also counts any file the change had touched at the pre-fix commit (`mb_base..base`), even after a fix restores it to the base branch's content. Add that clause to both the SKILL text and the docstring so they match `own`. (round 6) <!-- fp:c834d38ec8cb class:other -->
