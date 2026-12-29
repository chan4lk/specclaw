# Spec: Baseline for the repo-wide verify gates

**Change:** 076-gate-baseline
**Created:** 2026-12-28
**Status:** 🟡 Draft

## Overview

`specclaw-preset-check .` and `specclaw-quality-scan . --gate` judge the whole repo, so a repo with
violations older than specclaw fails every change's verify. A committed baseline,
`.specclaw/gate-baseline.json`, records the existing violations once; the gates then fail only on
violations not in it.

## Requirements

### Functional Requirements

- **FR-1** The baseline file is `.specclaw/gate-baseline.json`: `{"version": 1, "entries": [...]}`, one
  entry per line, each `{"tool", "rule", "file", "symbol", "count"}`. The key is tool + rule + file +
  symbol; no line numbers. `count` is how many violations share the key.
- **FR-2** Keys per violation:
  - preset-check `max_lines`: symbol `""`; `comment`: the comment text the report already prints;
    `layer`: the referenced project path.
  - quality-scan `complexity` (ccn over `complexity_high`) and `function_length` (length over
    `function_length_high`): the function name, one violation per rule broken.
  - quality-scan `duplicate`, only when `duplication_pct` is over `duplication_high`: one per clone pair,
    file = the pair's lower path, symbol = the other. If no pair is listed, one `duplication` violation
    with file `.`.
- **FR-3** `--write-baseline` on either tool replaces that tool's entries with the current scan and
  keeps the other tool's entries. quality-scan refuses (exit 2) when a tool did not run.
- **FR-4** With a baseline file, preset-check's `violations` holds only violations not in the baseline,
  exit 1 when any; quality-scan `--gate` fails (exit 1) only on such violations. Both add a `baseline`
  object: `file`, `baselined` (violations covered) and `stale` (entries, with the unmatched count, that
  no longer occur). quality-scan also lists `new`. Stale entries never fail.
- **FR-5** A baseline file that is unreadable, not JSON, of another version, or has a malformed or
  repeated entry: the gate exits 2 with a message naming the file; quality-scan prints
  `gate: "baseline_error"`. `--write-baseline` refuses to overwrite it.
- **FR-6** With no baseline file, both tools' output and exit codes are exactly today's. A tool that did
  not run is exit 2 (`gate: "not_run"`) whether or not a baseline exists.
- **FR-7** One reader and writer, `plugins/specclaw/lib/gate_baseline.py`, used by both tools.
- **FR-8** The verify SKILL and `presets/base.md` say how to read `baselined` and `stale` and how to
  create the baseline.

### Non-Functional Requirements

- **NFR-1** No other check, threshold, limit, timeout or cap changes.
- **NFR-2** python3 stdlib only; no bytecode written into the plugin.

## Acceptance Criteria

- **AC-1** New violation fails: preset-check exits 1 and quality-scan `--gate` exits 1 for a violation
  whose key is not in the baseline, while other violations are baselined.
- **AC-2** Baselined passes: after `--write-baseline`, the same tree exits 0 on both tools, the
  violations appear under `baseline.baselined`, and moving the violating code to other lines keeps it
  baselined.
- **AC-3** Stale reported: a baseline entry that no longer occurs is listed in `baseline.stale` and the
  exit is 0.
- **AC-4** Malformed fails closed: invalid JSON, a wrong version and a malformed entry each give exit 2
  and a message on both tools, and `--write-baseline` leaves the file unchanged.
- **AC-5** No baseline file: output and exit codes match today's on both tools (same JSON keys).
- **AC-6** A mutation of the reader for each of AC-1 to AC-4 is caught by a test.
- **AC-7** The touched suites (`run-preset-check-tests.sh`, `run-quality-scan-tests.sh`) and the CI
  steps pass as on upstream main; shellcheck gate passes.
- **AC-8** Every plugin and marketplace version is 0.9.25 (R1).

## Edge Cases

- Two violations share a key (the same comment text twice in a file): counts handle it; a third one is
  new.
- A baselined file that grows (more lines, higher ccn) stays baselined: the key names the symbol, not
  its size. A new function, comment or clone pair is new.
- A dangling symlink as the baseline is unreadable, so it fails closed.
- quality-scan without `--gate` never reads the baseline.
- python3 missing when a baseline exists: quality-scan exits 2 (`baseline_error`).
