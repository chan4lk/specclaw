# Code Review Report: 073-screenshot-no-zygote

**Reviewed:** 2026-12-27
**Model:** Sonnet 5.5
**Verdict:** APPROVED_WITH_NOTES

## Summary

3 findings: 0 BLOCK, 1 WARN, 2 NOTE

Notes: design.md absent, skipping D8. No reviews/ directory, nothing to dedupe. D9: every changed production/test file appears in a `Files:` list in tasks.md. I read the diff but did not run the suites. The new suite timed out at 120 s on this Windows host, so the pass results are unverified here. shellcheck is not installed here either.

## Findings

### [WARN] plugins/specclaw/tests/run-screenshot-tests.sh:20 — Test quality (hermeticity)
**Problem:** AC4 runs from `$TMP/bare` (`shot "$TMP/bare" ok "page.html" ...`). `require.resolve(name, { paths: [cwd, globalRoot] })` also walks every ancestor `node_modules` of `$TMP`, for example `/tmp/node_modules`. The suite only empties the global root (`export NPM_CONFIG_PREFIX="$TMP/empty-prefix" NODE_PATH=""`). A developer or CI image with `playwright` in `/tmp/node_modules` or a parent of `$TMPDIR` would make AC4 resolve the real module and fail, or run a real browser.
**Fix:** Put `$TMP` somewhere no ancestor has `node_modules`, or assert that nothing resolves before running AC4. A simple option is `mktemp -d` under a dir you create and check.

### [NOTE] plugins/specclaw/tests/run-lean-flow-tests.sh:36 — Test quality
**Problem:** `check "AC-4 screenshot exits 3 without npx" 'PATH="/usr/bin:/bin" ...'`. The script no longer looks for `npx`, only `node`. This test still passes only because no Playwright module resolves in the environment. If `node` is in `/usr/bin` and a global Playwright is installed, it would run a real capture. The name is also stale, and the file was not touched by this change. spec AC6 says the test "still passes", which is true, but the label now misdescribes it.
**Suggestion:** Rename it to "without playwright/node" in a follow-up. This is not required for this change.

### [NOTE] plugins/specclaw/bin/specclaw-screenshot:48 — Correctness (minor)
**Problem:** `printf '%s\n' "$log" | head -n 80 >&2`. When rc is 0 but `$out` is empty or missing, the log is empty, so it prints a blank line and exits 1 with no diagnostic.
**Suggestion:** `[ -n "$log" ] || log="capture produced no output file: $out"` before the print. This is optional.

## Verdict Rationale

The change meets the spec by reading.
- FR2: launch is exactly `chromium.launch({ args: ["--no-zygote"] })` with a 1280x800 viewport.
- FR3: lookup is the current directory, then `npm root -g`, trying `playwright` then `@playwright/test`.
- FR4: exit 3 comes only from a missing `node`, an unresolved module, or the anchored `^browserType\.launch: Executable doesn.t exist` test on `e.message`. No log text is matched.
- FR5: the log is capped with `head -n 80`.
- FR6: `require(mod)` sits outside any try. A broken install throws, Node exits 1, and bash relays the stack.
- NFR2: `browser.close()` runs in `finally`, and the launch-failure path has no browser to close.
- AC7: all 15 version files are touched.

The tests cover AC1 to AC5 with a fake module, and CI and the CLAUDE.md table are wired. The one WARN is a test-isolation weakness, not a product defect. No security issues: the URL and output path go to Node as `argv`, not interpolated into the script. Scope is clean.
