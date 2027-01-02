# Design: Fix proof accepts a measured repeat run for a timing fix

**Change:** 081-fix-proof-measured-timing

## Approach

New `plugins/specclaw-review/lib/review_proof.py`:

- moved unchanged from `review_core.py`: `_proof_file`, `recorded_proofs`, `record_proof` (gains a
  `measured` dict argument) and `with_recorded_proof` (gains the measured branch).
- `MEASURED = ("runs", "load", "failures_before", "failures_after")`.
- `_measured_fields(cfg, e)`: checks FR-2 1-5, returns the first failing reason or `None`.
- `_measured_gap(cfg, e, proof)`: `_measured_fields`, then checks 6-10 with `git cat-file -e`,
  `git merge-base --is-ancestor` and `rc._final_pass_drift`.
- `with_recorded_proof`: returns early unless `failed`/`not_proven` with tests. Newest record first: a
  measured record with no gap → `proven`; a measured record with a gap remembers the first (newest) gap;
  an ordinary record keeps today's rule and only for `not_proven`. Nothing accepted and a gap seen → the
  proof with `; measured proof rejected: <gap>` appended to its reason.
- `record_proof`: the four measured flags all or none; `mutation` only with them; `_measured_fields` on the
  entry before writing (FR-5; check 9 is the existing ancestor check).

`review_proof` imports `review_core as rc` for `git`, `change_dir`, `resolve_since`, `ReviewError` and
`_final_pass_drift`. `review_core.run_round` imports `review_proof` inside the function (the modules would
otherwise import each other at load time). `bin/specclaw-review` imports `review_proof` and adds the flags
(`type=int` for the counts, so argparse refuses `fifty` with exit 2).

## File Changes

| File | Change |
|------|--------|
| `plugins/specclaw-review/lib/review_proof.py` | new: moved recorded-proof code + measured checks |
| `plugins/specclaw-review/lib/review_core.py` | recorded-proof code removed; `run_round` calls `review_proof.with_recorded_proof` |
| `plugins/specclaw-review/bin/specclaw-review` | `proof` flags and output |
| `plugins/specclaw-review/skills/review/SKILL.md` | measured proof paragraph; `proof_min_runs` in the config table |
| `plugins/specclaw-review/tests/run-review-tests.sh` | AC-1..AC-4 rows |
| `.specclaw/gate-baseline.json` | `review_core.py` entry lowered to its new length |
| version files | bump |

## Decisions

- `passed_on` uses the ordinary recorded run's drift rule (only records after it), stricter than "test
  files unchanged": the measurement is of these tests on this code, so a later code change is a new fix
  that needs its own proof.
- A measured record may override `failed`, an ordinary one may not: for a timing test one pass at the
  pre-fix commit is the expected outcome and N runs under load are the stronger evidence.
- No automatic running of the N runs: load needs the developer's machine; the gate checks the record.
