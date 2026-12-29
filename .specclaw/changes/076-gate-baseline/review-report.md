# Code Review Report: 076-gate-baseline

**Reviewed:** 2026-12-28
**Model:** claude-sonnet-5-5
**Verdict:** APPROVED_WITH_NOTES

## Summary

1 finding: 0 BLOCK, 0 WARN, 1 NOTE. D8 and D9 were checked against design.md and tasks.md. Findings already recorded in review/round-1..4.json and follow-ups.md were not repeated. I started both test suites but did not wait for them to finish, so no pass/fail result is claimed here.

## Findings

### [NOTE] plugins/specclaw/lib/gate_baseline.py:70 - Correctness (leftover temp file)
**Problem:** `with open(p + ".tmp", "w", ...)` writes into the repo's `.specclaw/` directory. If the process dies before `os.replace(p + ".tmp", p)`, a stray `gate-baseline.json.tmp` is left behind as an untracked file. The next `git ls-files --others` scan then sees it. It is not a code file, so the gates ignore it. This is separate from the concurrency follow-up, which covers lost updates.
**Suggestion:** Fold into the already-deferred unique-temp-name follow-up (`tempfile.NamedTemporaryFile(dir=..., delete=False)`).

## Verdict Rationale

I traced the reader and writer, both gate integrations and the jq violation list against the spec. All of FR-1 to FR-7 hold.

- **Fail closed:** `load()` fails closed on a dangling symlink, a directory, a non-UTF-8 file, a wrong version, a malformed entry and a repeated key. `--write-baseline` calls `load()` first, so it refuses to overwrite a bad file.
- **Keys:** they carry no line numbers. The preset-check `symbol()` maps to `text` for `comment`, `references` for `layer` and `""` for `max_lines`, which matches FR-2.
- **Gate equivalence:** the `$violations != []` gate in quality-scan is equivalent to the old condition (`$pct > duplication_high` or any high-level function). The `duplication_pct > duplication_high | not` precedence in jq parses as intended. The numeric-looking file and function names are protected by `tostring`.
- **No-baseline path (FR-6):** unchanged. `violations` is stripped from `out.json`, so the output keys match today's.
- **Exec bits:** the `100755` mode on both `bin/` scripts is preserved in the commit. The `old mode / new mode` lines appear only in the working-tree diff from the WSL checkout.
