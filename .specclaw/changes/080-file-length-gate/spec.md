# Spec: File length limit, enforced by default

**Change:** 080-file-length-gate
**Created:** 2027-01-01
**Status:** 🟡 Draft

## Overview

A new verify gate, `specclaw-file-length`, fails on a production source file longer than
`quality.file_length_max` (default 500). It is on for every project unless its config turns it off, and
files already over the limit are held to their current length through the change 076 baseline.

## Step 0: what reads the file length settings today

- `plugins/specclaw/templates/config.yaml:348-349` writes `file_length_warn: 500` and
  `file_length_high: 1000`; the block's header (`:330-339`) says "Nothing here gates anything".
- `plugins/specclaw/lib/quality-scan.sh:152-153` holds the same defaults in `load_thresholds`, and
  `:191` emits them.
- The only readers are `/specclaw-bf:bf-quality`'s bands: `plugins/specclaw-bf/bin/specclaw-bf-quality-collect:1070-1072`
  (per-module warn/high counts) and `:1162-1165` (QI register entries). Advisory only.
- `plugins/specclaw/bin/specclaw-quality-scan:102-110` builds the `--gate` violation list from complexity,
  function length and duplication only; `:113` does not even print the file length thresholds.
- `plugins/specclaw/bin/specclaw-preset-check:158,181-182` gates `preset_overrides.max_lines` (default
  80, tests included), a preset rule, not this limit.
- Verify: the lean `skills/verify/SKILL.md:11-13` runs preset-check, quality-scan `--gate` and
  `specclaw-verify size`; the full `references/full/verify.md:69-75` runs only the size cap. Neither
  checks file length at 500.
- Production-line classification: `plugins/specclaw/bin/specclaw-verify:550-559` (`SIZE_EXCLUDE`,
  `SIZE_EXCLUDE_CASED`) plus `pr.size_exclude` (`:573-576`).
- Baseline: `plugins/specclaw/lib/gate_baseline.py:13-14` (`TOOLS`, `FIELDS`), `:36-45` (entry check),
  `:51-60` (`split`), `:63-74` (`write`).

## Requirements

### Functional Requirements

- **FR-1** `specclaw-file-length [<root>] [--write-baseline]` reports, as JSON, every production source
  file longer than the limit: `{rule: "file_length", file, lines, max}`. Exit 1 when any, 0 when none.
- **FR-2** Limit: `quality.file_length_max`, a whole number; 500 when the key is absent or empty. `0`
  turns the gate off: exit 0, `"max": 0`, a stderr line saying so. Any other value is exit 2.
- **FR-3** Production source file: listed by `git ls-files --cached --others --exclude-standard`, a
  regular file (not a link), with a source extension (the languages of `lib/quality-scan.sh`'s
  capability table except `.sql`, plus `.vue` and `.svelte`) or extensionless with a `#!` first line.
  Left out: the `test` and `other` paths of the shared list (the size cap's list), `pr.size_exclude`,
  and a short vendored and generated list for file length only. Markdown, docs and data files have no
  source extension.
- **FR-4** Tests: `quality.file_length_tests: true` counts the `test` paths; `false` or absent leaves
  them out; any other value is exit 2.
- **FR-5** The size cap's paths move out of `bin/specclaw-verify` into `lib/non-production-paths.txt`
  (`<group> <case> <glob>` lines). `specclaw-verify size` reads its `test` and `other` groups and counts
  exactly as before.
- **FR-6** Shrink-only baseline: a `file-length` entry in `.specclaw/gate-baseline.json` is
  `{tool, rule, file, symbol, lines}`, where `lines` is the file's length when recorded. A listed file
  passes (in `baseline.baselined`) while its length is at most `lines`; longer, it is a violation with
  `baseline_lines`. An unlisted file over the limit is a violation. An entry whose file is no longer
  over the limit is in `baseline.stale` and does not fail. `--write-baseline` records every current
  violation with its length and keeps the other tools' entries.
- **FR-7** A `file-length` entry with `count` in place of `lines`, or `lines` not a whole number above 0,
  is malformed: exit 2 on every tool that reads the baseline, as for 076's other malformed entries.
  Preset-check and quality-scan keep `file-length` entries when they write theirs.
- **FR-8** Not a git work tree, or `git ls-files` failing: exit 2. `--write-baseline` with the gate off:
  exit 2.
- **FR-9** Verify runs `specclaw-file-length .` in both flows; a non-zero exit is a FAIL.
- **FR-10** `templates/config.yaml` writes `file_length_max: 500` and `file_length_tests: false` under
  `quality:`, and its header no longer says nothing there gates.
- **FR-11** Guidance: the plan and build references and SKILLs say new code is planned so no file passes
  the limit and a file nearing it is split inside the change; `presets/base.md` names the gate.
- **FR-12** This repo commits `.specclaw/gate-baseline.json` with its current oversize files.

### Non-Functional Requirements

- **NFR-1** The size cap's counts, preset-check, quality-scan's verdicts and bf-quality's bands do not
  change.
- **NFR-2** python3 stdlib only; no bytecode written into the plugin.
- **NFR-3** No file this change touches that is over 500 lines grows.
- **NFR-4** At most 400 production lines for the whole PR.

## Acceptance Criteria

- **AC-1** A 501-line `src/big.py` exits 1 and names `src/big.py` with `lines` 501; a 500-line file exits
  0; an extensionless 501-line file with a `#!` first line exits 1.
- **AC-2** Each of these at 501 lines exits 0: `tests/t.py`, `src/a.test.ts`, `src/FooTest.java`,
  `src/generated/g.py`, `vendor/v.go`, `yarn.lock`, `README.md`, `docs/guide.txt`, `data.json`, a path
  in `pr.size_exclude`. With `quality.file_length_tests: true`, `tests/t.py` exits 1.
- **AC-3** `file_length_max: 300` fails a 301-line file; `0` exits 0 with the off line; `abc` exits 2;
  no config uses 500; `file_length_tests: maybe` exits 2; a directory that is not a git work tree exits 2.
- **AC-4** Shrink-only: after `--write-baseline` the tree exits 0 with the file in `baseline.baselined`;
  one more line exits 1 with `baseline_lines`; fewer lines (still over) exits 0; a new 501-line file
  exits 1; a 499-line file grown to 501 exits 1; a baselined file cut to 400 lines is `stale` and exits 0.
- **AC-5** Baseline trust: a `file-length` entry with `count`, with `lines: 0`, or with `lines: "9"`
  exits 2 on `specclaw-file-length` and on `specclaw-preset-check`; preset-check's `--write-baseline`
  keeps the `file-length` entries and their `lines`.
- **AC-6** `specclaw-init`'s config has `file_length_max: 500`; `run-size-cap-tests.sh` passes
  unchanged with the moved list.
- **AC-7** The verify SKILL, `references/full/verify.md`, the plan and build SKILLs and references and
  `presets/base.md` name `specclaw-file-length`; the lean SKILLs stay within 300 words.
- **AC-8** A mutation of the code behind each of AC-1 to AC-6 is caught by a test.
- **AC-9** The touched suites and the CI steps pass as on upstream main; the shellcheck gate passes;
  this repo's own `specclaw-file-length .` exits 0 with its baseline; every plugin and marketplace
  version is bumped together (R1).

## Edge Cases

- A file with a last line and no newline counts that line.
- CRLF files count one line per CRLF.
- A symlink is skipped: its target is counted where it lives, if tracked.
- A tracked file deleted in the work tree is skipped.
- A baselined file renamed is a new violation plus a stale entry.
- A file at exactly the limit passes.
- The shared list read with CRLF line ends (a Windows checkout) still matches.
