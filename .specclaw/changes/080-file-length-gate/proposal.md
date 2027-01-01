# Proposal: File length limit, enforced by default

**Created:** 2027-01-01
**Status:** ✅ Approved

## Problem

`quality.file_length_warn: 500` and `file_length_high: 1000` exist in `templates/config.yaml` and
`lib/quality-scan.sh` (`load_thresholds`), but only `/specclaw-bf:bf-quality` reads them, as advisory
bands. No verify gate checks file length at 500: `specclaw-quality-scan --gate` gates complexity,
function length and duplication only, and `specclaw-preset-check` gates the preset's 80-line
`max_lines`, which only preset projects meet. So files grow past 500 and 1000 lines with nothing in
verify stopping them, and the repos that use specclaw, this one included, carry many such files.

The developer, 2027-01-01: "I want all those above 500 lines split into multiple files... And enforce
that rule and make it by default." And: "let's implement them into specclaw. no need to wait for me,
merge them as you get them ready."

## Proposed Solution

- A new gate, `specclaw-file-length [<root>] [--write-baseline]`: a production source file longer than
  `quality.file_length_max` (default 500) is a violation, exit 1. Verify runs it in both flows and any
  non-zero exit is a FAIL.
- Production source file: a tracked or untracked-not-ignored file with a source-code extension or a
  shebang, not matched by the paths `specclaw-verify size` leaves out of production lines (tests,
  `.specclaw/`, lockfiles, generated files, `pr.size_exclude`) nor by a short vendored and generated
  list that applies to file length only. That path list moves out of `bin/specclaw-verify` into one
  data file both tools read. Markdown, docs and data files have no source extension, so they are out.
- Tests are out by default; `quality.file_length_tests: true` counts them.
- Configurable: `quality.file_length_max: <n>`; `0` turns the gate off, visibly in config. A project
  with no key gets 500. `specclaw-init`'s template writes both keys.
- Shrink-only for existing oversize files, through the change 076 baseline
  (`.specclaw/gate-baseline.json`): a file-length entry records the file's line count. A baselined file
  passes while it is no longer than that count; growing fails, a new oversize file fails, a file newly
  crossing the limit fails. A file back under the limit shows as `stale`.
- Guidance: the plan and build references (full and lean) and `presets/base.md` say new code is planned
  so no file passes the limit, and a file nearing it is split inside the change.
- This repo commits its own baseline, so its oversize files may shrink but not grow.

## Scope

### In Scope
- `plugins/specclaw/bin/specclaw-file-length` (new), `lib/gate_baseline.py` (line-count entries),
  the shared path list (new data file) and `bin/specclaw-verify` reading it.
- `templates/config.yaml`, verify SKILL and `references/full/verify.md`, plan and build SKILLs and
  references, `presets/base.md`.
- Tests: a new `run-file-length-tests.sh` registered in CI, with failing-first rows and a mutation per AC.
- `.specclaw/gate-baseline.json` for this repo.
- Version bump on every plugin and the marketplace.

### Out of Scope
- Splitting this repo's existing oversize files (follow-up changes, production first).
- Any change to the size cap, preset-check's `max_lines`, quality-scan's gate or bf-quality's bands.

## Impact

- **Size:** bounded — one new gate over the existing baseline file.
- **Files affected:** ~25 (most are version files and one-line guidance)
- **Complexity:** medium
- **Risk:** medium — a wrong path rule either misses files or fails verify on non-production files;
  rows cover each class. Projects with oversize files fail verify until they commit a baseline; the
  verify text names the command.

## Open Questions

- None. The developer set the rule, the default, the shrink-only treatment and the opt-out.

---

**To proceed:** Review this proposal and approve to begin planning.
