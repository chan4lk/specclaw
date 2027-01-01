# Design: File length limit, enforced by default

**Change:** 080-file-length-gate

## Approach

A new python3 gate, `plugins/specclaw/bin/specclaw-file-length`, shaped like `specclaw-preset-check`
(same JSON report, same exit codes, same baseline calls):

1. Read `quality.file_length_max` (default 500), `quality.file_length_tests` (default false) and
   `pr.size_exclude` from `.specclaw/config.yaml` the way `yaml_val` does: the first indented
   `key:` line in the column-0 section, inline comment and quotes stripped.
2. Build git glob pathspecs from `lib/non-production-paths.txt` (`test` unless tests count, `other`,
   `length`) and `pr.size_exclude`, then `git ls-files -z --cached --others --exclude-standard -- .
   <pathspecs>`. Git does the matching, so the size cap and this gate match paths with one engine.
3. Keep regular files with a source extension, or extensionless with a `#!` first line; count lines with
   `bytes.splitlines()`; over the limit is a violation.
4. Apply the baseline with `gate_baseline.load/split/write`, exactly as preset-check does.

`lib/gate_baseline.py` learns one sized tool: `file-length` entries carry `lines` in place of `count`.
`load` checks each entry against the measure of its tool and stores that number as the Counter value;
`split` holds a `file-length` violation while its `lines` is at most the stored number, and marks an
entry stale when nothing matched it; `write` stores the violation's `lines`. One `row()` turns a key and
its number into an entry, for `write` and for `stale`.

`bin/specclaw-verify`'s `cmd_size` reads the `test` and `other` lines of the shared list instead of its
two arrays. The list holds exactly the same globs and case flags, so the size cap counts the same.

## File Changes

| File | Change |
|---|---|
| `plugins/specclaw/bin/specclaw-file-length` | new: the gate |
| `plugins/specclaw/lib/non-production-paths.txt` | new: the size cap's globs plus the `length` group |
| `plugins/specclaw/lib/gate_baseline.py` | `file-length` tool with `lines` entries |
| `plugins/specclaw/bin/specclaw-verify` | `cmd_size` reads the shared list (the file shrinks) |
| `plugins/specclaw/tests/run-file-length-tests.sh` | new: AC-1 to AC-7 rows |
| `.github/workflows/ci.yml` | run the new suite |
| `plugins/specclaw/templates/config.yaml` | `file_length_max`, `file_length_tests`; header; size list pointer |
| `plugins/specclaw/skills/verify/SKILL.md`, `references/full/verify.md` | run the gate; read its output |
| `plugins/specclaw/skills/plan/SKILL.md`, `references/full/plan.md` | plan files under the limit |
| `plugins/specclaw/skills/build/SKILL.md`, `references/full/build.md` | split a file nearing the limit |
| `plugins/specclaw/presets/base.md` | name the gate |
| `.specclaw/gate-baseline.json` | this repo's oversize files |
| version files (R1) | next patch version |

## Key Decisions

- **A new key, `file_length_max`, not `file_length_warn`.** `warn`/`high` are bf-quality's advisory
  bands; making `warn` a hard gate would change what those reports mean. The new key defaults to the
  same 500.
- **Its own gate, not a quality-scan rule.** quality-scan's gate needs lizard and jscpd and exits 2
  without them, and only the lean verify runs it; file length needs neither, and must run in both flows.
  Nor a preset-check rule: preset-check's `max_lines` is a preset's 80-line rule that binds tests.
- **The size cap's path list, shared as data.** The brief asks for the size cap's classification. Bash
  and python both read a plain `<group> <case> <glob>` file, and git matches the globs for both.
  Vendored and generated code the size cap counts sits in a `length` group, so the size cap is
  unchanged.
- **Source by extension or shebang.** Leaving out markdown, docs and data by "not code" is one rule,
  where listing every non-code type is not. Extensionless scripts (this repo's `bin/`) are code.
- **`lines` in place of `count` for the sized tool.** A count of violations means nothing for one file;
  the recorded length is what shrink-only compares against. A file that shrinks keeps its recorded
  ceiling until someone re-runs `--write-baseline`, visibly in the diff.
- **Off is `0`, in config.** An explicit, reviewable opt-out; no flag or environment switch.

## Risks

- A project with oversize files fails verify once it upgrades, until it commits a baseline. The verify
  text names the command; that is the rule the developer asked for.
- The parallel change 079 may grow a file this repo baselines; its verify then fails, as intended.
- A new source extension not in the list is not checked; the list is one place to extend.
