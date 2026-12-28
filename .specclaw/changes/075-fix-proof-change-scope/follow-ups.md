# Follow-ups

Deferred by the review loop: minors and pre-existing findings.

- [minor B2] `plugins/specclaw-review/tests/run-review-tests.sh:447` The `revert` variant does not exercise the fix. `b.py` is changed and then reverted, so its net diff over `base..HEAD` is empty. `changed_files(cfg, base)` already omits it, so `code_fix` is false even before this change and the case stays green with the `f in own` clause removed. Replace it with a variant that fails without the fix, for example a plain merge of main that brings in non-test code, or code reaching the branch through a merge that also touches a file the change edited. The `cherry-pick` variant does cover the fix, since `c.py` would count as code without `f in own`. (round 2) <!-- fp:49b82fcf5f0c class:other -->
