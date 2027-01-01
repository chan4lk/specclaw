# Follow-ups

Deferred by the review loop: minors and pre-existing findings.

- [x] [minor B6] (fixed in 081 on coordinator decision: empty `--mutation` refused, `--load` stripped) `plugins/specclaw-review/lib/review_proof.py:103` `--mutation ''` (or only whitespace) on a measured proof is dropped without a word, while `--mutation` without a measured proof is refused. The `--load` value is also stored without stripping. Fix: strip both, and refuse an empty `--mutation` instead of discarding it. (round 2) <!-- fp:d06119869299 class:other -->
- [review tool, not 081] Round 1 `--final` (Windows Git Bash, default `claude -p` backend, opus) exited 3 "NOT RUN:
  backend output holds no JSON array of findings" (`review/round-1.json`, 214 s). `call_backend`/`parse_findings`
  keep neither the raw backend output nor a tail of it in the error, so the cause cannot be read back. Round 2,
  same environment and command, run through a wrapper that saved stdout (`C:\Users\Public\s081\diag.py`), got a
  valid 2412-byte JSON array (rc 0, empty stderr) and parsed: no parser defect shown, round 1 was a transient
  backend reply without the array. Follow-up: on exit 3 save the raw reply under `review/` (or put its tail in
  the error) so the next one is diagnosable.
- [x] [minor B10] (fixed in 081: SKILL measured-run text now says "only records or docs changed after") `plugins/specclaw-review/skills/review/SKILL.md:57` The docs disagree on the same check. The new measured-run text says a record holds only when 'only records follow `--passed-on`'. The paragraph above it describes the same `_final_pass_drift` check as 'only records or docs changed after `--passed-on`'. Use one wording that matches what `_final_pass_drift` allows. (round 3) <!-- fp:e24f4cec3c44 class:other -->
- [minor B5] `plugins/specclaw-review/lib/review_proof.py:61` The mutation result (`mutation`, `mutation_failures`) is a bare self-reported number. It is not tied to a commit, a test blob or a command, and the gate only checks it equals `runs`. Record the commit (or the test blobs) the mutation run used, so a reader can see which test it ran. (round 4) <!-- fp:9862735f1d51 class:other -->
