# Verification Report: 083-split-part-size-base

**Verified:** 2027-01-02
**Model:** Opus 5.5
**Verdict:** PASS

## Acceptance Criteria

- ✅ **AC-1:** part 2 (3 lines over part 1's 5, cap 6) with `Split: part 2 of 2, base <sha>` exits 0 with `3 production lines for part 2 of 2, against <sha> @ <sha10>`; with no Split line the same repo exits 1 at 8 lines; a branch-name base with a bold label and a lean `change.md` line work the same.
- ✅ **AC-2:** 7 lines of the part's own with cap 6 exits 1 (`7 production lines for part 2 of 2, … over the 6-line cap`).
- ✅ **AC-3:** exit 2 with the cause, never a base-branch count, for an unresolvable base, a base not an ancestor of HEAD, a Split line that does not parse, text after the ref, part 0, part 3 of 2 and two Split lines.
- ✅ **AC-4:** mutations M1, M2, M3a–M3d each caught (exit 1), `reports/T1.md`.
- ✅ **AC-5:** docs in `references/full/verify.md` (Split parts), `templates/tasks.md`, `plugins/specclaw/CLAUDE.md`; `specclaw-file-length .` exit 0; size 82 of 400; all 14 `plugin.json` and 7 marketplace entries read 0.9.33.

## Test Results

- Windows Git Bash (WSL held for 079/082 by the coordinator):
  - Red, `run-size-cap-tests.sh` on origin/main's code: exit 1, every new 083 row but the no-Split-line row failed.
  - Green, the file's 083 section (`C:/Users/Public/s083/size083.sh`): exit 0, 14 PASS, 0 FAIL.
  - The 11 `base_branch parity` rows fail in this Windows CRLF checkout on origin/main too (`want` carries a `\r`); pre-existing, environmental. CI (Linux) runs the whole file.
- `python3 plugins/specclaw/bin/specclaw-file-length .`: exit 0.
- `bash plugins/specclaw/bin/specclaw-verify size .specclaw 083-split-part-size-base`: exit 0, 82 production lines against origin/main @ 5a2e3cbdea (cap 400).
- Review: round 1 (sonnet) clean 0/0/4; round 2 `--final` (opus) exit 0, clean 0/0/3 at df78d65509.
  `specclaw-review verdict --change 083-split-part-size-base`: exit 0, `Review: CLEAN · 2 rounds, final pass df78d65509, models sonnet/opus; last round 0/0/3 b/M/m`.
- No UI: no screenshots.

## Issues Found

No blocking issues. Minors in `follow-ups.md`.

## After the PR's first CI run

CI failed `run-lean-flow-tests.sh` AC-5: the lean `skills/verify/SKILL.md` was 320 words against its 300-word cap
after 083's added sentence. The sentence is removed (296 words, the AC-5 row passes in Git Bash); the Split line
is documented in `references/full/verify.md`, `templates/tasks.md` and the `size` output itself.
