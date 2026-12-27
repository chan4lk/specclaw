# Verification Report: 073-screenshot-no-zygote

**Verified:** 2026-12-27
**Model:** Sonnet 5.5
**Verdict:** PASS

## Acceptance Criteria

- ✅ **AC-1:** install-guide target with crashing navigation exits 1, not 3 — script's exit 3 is chosen only by module lookup or `/^browserType\.launch: Executable doesn.t exist/`; goto crash goes to `process.exit(1)`. Test "AC1 crash under an 'install' path exits 1" PASS; old script gave 3 (8 FAIL pre-change). Real sandbox: new helper exit 0, old exit 3.
- ✅ **AC-2:** stderr carries every line of a multi-line error — `printf '%s\n' "$log" | head -n 80 >&2`; test greps "Target crashed" and FAKE-LAST-LINE, PASS.
- ✅ **AC-3:** success exits 0, prints path, writes file, launch got `--no-zygote` — `chromium.launch({ args: ["--no-zygote"] })`; `echo "$out"; exit 0`; both AC3 tests PASS. Real Playwright log showed `--no-sandbox --no-zygote`, 1280x800 PNG.
- ✅ **AC-4:** no resolvable module exits 3 naming lookup — `console.error("playwright unavailable: no playwright module in " + paths.join(", ")); process.exit(3)`; AC4 test PASS.
- ✅ **AC-5:** launch error "browserType.launch: Executable doesn't exist" exits 3 — regex test in the launch catch; AC5 test PASS.
- ✅ **AC-6:** lean-flow AC-4 still passes — `run-lean-flow-tests.sh` exit 0, "AC-4 screenshot exits 3 without npx" passes.
- ✅ **AC-7:** all plugin versions bumped to the same value — marketplace.json (7 entries) and all 14 plugin.json files read 0.9.22.

## Test Results

- run-screenshot-tests.sh at HEAD: exit 0, 9 PASS (Windows Git Bash and Linux WSL); against the pre-change script: 8 FAIL.
- run-lean-flow-tests.sh: exit 0, all pass.
- shellcheck 0.12.0 on both changed scripts: clean. specclaw-verify size: 88 production lines vs cap 400.

## Issues Found

No blocking issues. Follow-up (NOTE): lean-flow test label says "npx" though the helper no longer uses npx.

## Summary

**Passed:** 7/7 criteria
**Failed:** 0/7 criteria
**Verdict:** PASS

**Code Review:** APPROVED_WITH_NOTES — 3 findings: 0 BLOCK, 1 WARN, 2 NOTE

size cap: 89 production lines against origin/main @ 34e82a8a81 (cap 400)
