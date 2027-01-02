# Follow-ups

Deferred by the review loop: minors and pre-existing findings.

- [minor B4] `plugins/specclaw-review/lib/review_drift.py:38` `_ancestor` is a second copy of `review_proof._ancestor` (`git merge-base --is-ancestor`). Reuse one helper, for example `rc`'s or a shared one, so the two cannot diverge. Separately, `review_proof` calls `rc._final_pass_drift` at two sites and now picks up the base-merge exemption, but no test covers that path. (round 1) <!-- fp:f79870fa7338 class:other -->
- [minor B10] `plugins/specclaw-review/lib/review_drift.py:63` The `_own_diff` docstring says the values are '(modes, blob ids or manifest text)', but the code stores `(old_mode, new_mode, old, new)`, and for unequal manifests the values are blob ids, not text. Fix the docstring so it matches the code, or change the code as in the major finding above. (round 1) <!-- fp:f8343bdced06 class:other -->
