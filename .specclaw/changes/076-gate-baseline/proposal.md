# Proposal: Baseline for the repo-wide verify gates

**Created:** 2026-12-28
**Status:** ✅ Approved

## Problem

`specclaw-preset-check .` and `specclaw-quality-scan . --gate` check the whole repo. In a repo that already
had violations before specclaw (seen in bistec-agent-platform), every change's verify fails on code the
change never touched, or needs a hand argument that the failure is "not ours". Neither tool has a
baseline, allowlist or diff-only mode, so the gate cannot tell old violations from new ones, and a
verifier learns to wave its failures through.

## Proposed Solution

One committed baseline file per repo, `.specclaw/gate-baseline.json`, shared by both gates:

- Each entry is a stable key that survives line moves: tool + rule + file + symbol (function name, comment
  text, referenced project, or the other file of a clone pair), with a count for repeats. No line numbers.
- `--write-baseline` on each tool writes or refreshes that tool's entries from the current scan, keeping
  the other tool's. The file is committed, so new entries show up in the PR diff for a reviewer.
- Gate mode: a violation not in the baseline fails exactly as today. One in the baseline is reported as
  `baselined`. A baseline entry that no longer occurs is reported as `stale` and does not fail.
- Fail closed: an unreadable or malformed baseline fails the gate (exit 2, a clear message), never
  allows everything; a tool that did not run keeps exit 2; with no baseline file the behaviour and output
  are exactly today's.
- One reader/writer, `plugins/specclaw/lib/gate_baseline.py`, imported by `specclaw-preset-check` and run
  by `specclaw-quality-scan`.
- The verify SKILL, the full verify reference, the presets text and `specclaw-verify`'s help say how to
  read `baselined` and `stale`, and the command that creates the baseline.

## Scope

### In Scope
- `plugins/specclaw/lib/gate_baseline.py` (new, shared).
- `specclaw-preset-check`: apply the baseline, `--write-baseline`.
- `specclaw-quality-scan`: apply the baseline under `--gate`, `--write-baseline`.
- Tests in `run-preset-check-tests.sh` and `run-quality-scan-tests.sh`: new violation fails, baselined
  passes, stale reported, malformed fails closed, no file behaves as today; mutation runs for each.
- Docs: verify SKILL, `references/full/verify.md`, `presets/base.md`, `specclaw-verify` usage text.
- Version bump to 0.9.25 on every plugin and the marketplace.

### Out of Scope
- Any other check, threshold, limit, timeout or cap.
- A diff-only or per-change mode.
- Auto-pruning stale entries (a refresh with `--write-baseline` removes them, visibly in the diff).

## Impact

- **Size:** architectural — a new committed file format and a shared reader both gates depend on.
- **Files affected:** ~10 (estimated)
- **Complexity:** medium
- **Risk:** medium — a bug in the reader could hide violations; the fail-closed rules and mutation tests
  are there for that.

## Open Questions

- None. The design decisions (baseline, stable keys, write command, stale not failing, fail closed,
  shared reader) were made by the developer before this proposal.

---

**To proceed:** Review this proposal and approve to begin planning.
