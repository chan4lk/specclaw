# Design: Baseline for the repo-wide verify gates

**Change:** 076-gate-baseline

## Approach

A shared python3 module, `plugins/specclaw/lib/gate_baseline.py`:

- `load(root)` returns `None` with no file, else a `Counter` of `(tool, rule, file, symbol) -> count`;
  raises `BaselineError` on anything it cannot trust (FR-5).
- `split(tool, violations, base, symbol)` returns `{file, new, baselined, stale}`. The first `count`
  violations per key are baselined, the rest new; unmatched counts of this tool's entries are stale.
- `write(root, tool, violations, symbol)` loads first (so a malformed file is refused), keeps the other
  tool's entries, writes sorted entries one per line through a temp file and `os.replace`.
- A CLI, `gate_baseline.py apply|write <tool> <root>`, reads violations as a JSON array on stdin and
  exits 2 on `BaselineError`.

`specclaw-preset-check` imports the module (`sys.dont_write_bytecode`), and keys a violation on its
existing `text` (comment) or `references` (layer) field, so its report gains no new per-violation field.

`specclaw-quality-scan` builds the violation list with jq from its own report (FR-2), which fails exactly
when today's gate fails, and runs the CLI only under `--gate` with a baseline file present, or with
`--write-baseline`. The file test is `[ -e ] || [ -L ]`, so a dangling link reaches the reader and fails.

## File Changes

| File | Change |
|---|---|
| `plugins/specclaw/lib/gate_baseline.py` | new: reader, splitter, writer |
| `plugins/specclaw/lib/gate_baseline_cli.py` | new: the apply/write CLI quality-scan runs (split out to keep the module within `max_lines`) |
| `plugins/specclaw/bin/specclaw-preset-check` | `--write-baseline`; apply the baseline |
| `plugins/specclaw/bin/specclaw-quality-scan` | `--write-baseline`; apply the baseline under `--gate` |
| `plugins/specclaw/tests/run-preset-check-tests.sh` | AC-1 to AC-5 rows |
| `plugins/specclaw/tests/run-quality-scan-tests.sh` | AC-1 to AC-5 rows |
| `plugins/specclaw/skills/verify/SKILL.md`, `plugins/specclaw/presets/base.md` | how to read and create it |
| version files (R1) | 0.9.25 |

## Key Decisions

- **One file for both tools**, keyed by tool: one thing to commit and review.
- **Counts, not a set**: a repeated key cannot hide a further violation of the same key.
- **quality-scan duplication is baselined per clone pair**: the gate is a repo-wide percentage, so the
  pairs are the violations while it is over `duplication_high`; a new pair fails. When the percentage
  is over the limit with no listed pair, one `duplication` violation stands in, so an empty baseline
  always gives today's verdict.
- **Exit 2 for a bad baseline**: it is a configuration error, like a tool that did not run, and every
  verify reads non-zero as FAIL.
- **`specclaw-verify` is not changed**: it neither runs these gates nor describes them; the verify SKILL
  is where agents are told how to read them, and `references/full/verify.md` does not mention them.

## Risks

- A reader bug that allows everything: mitigated by AC-4 and the AC-6 mutations.
- A symbol rename (function renamed) shows as one new violation and one stale entry: intended.
