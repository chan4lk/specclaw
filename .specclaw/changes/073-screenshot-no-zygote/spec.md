# Spec: specclaw-screenshot works inside container sandboxes

**Change:** 073-screenshot-no-zygote
**Created:** 2026-12-27
**Status:** 🟡 Draft

## Overview

`specclaw-screenshot` crashes Chromium in container sandboxes that refuse `capget`/`capset`, because
the Playwright CLI launches it without `--no-zygote`. The helper then reports the crash as exit 3
"playwright unavailable" whenever the page path contains `install` or `not found`, and prints only the
log's first line. This change takes the screenshot through Playwright's Node API with `--no-zygote`,
decides "unavailable" from the failure's structure instead of log text, and prints the full log.

## Requirements

### Functional Requirements

- **FR1.** The command line is unchanged: `specclaw-screenshot <url|path[#anchor]> <out.png>`; exit 0
  written (prints the output path), 2 usage or missing file, 3 Playwright unavailable, 1 capture failed.
- **FR2.** The capture uses Playwright's Node API: `chromium.launch({ args: ['--no-zygote'] })`, a
  1280×800 viewport, `page.goto(url)`, `page.screenshot({ path })`. No other launch argument is added.
- **FR3.** The module is resolved from the current directory, then the global npm root
  (`npm root -g`), trying `playwright` then `@playwright/test`.
- **FR4.** Exit 3 happens only when: `node` is not on PATH; neither module resolves; or
  `chromium.launch` throws an error whose message starts with
  `browserType.launch: Executable doesn't exist`. No log text is ever regex-matched to choose exit 3.
- **FR5.** On exit 1 or 3, stderr carries the whole log, bounded to its first 80 lines.
- **FR6.** A module that resolves but fails to load (a broken install) is exit 1 with its error, not 3.

### Non-Functional Requirements

- **NFR1.** No new dependency; bash plus an inline Node script, in the one existing file.
- **NFR2.** The browser is closed on every path once it is launched.
- **NFR3.** shellcheck-clean, like every other `bin/` script.

## Acceptance Criteria

- **AC1.** A target under a directory named `install-guide`, with a Playwright whose page navigation
  crashes, exits 1, not 3. (Fails on today's script.)
- **AC2.** On that crash, stderr carries every line of a multi-line error, not just the first.
  (Fails on today's script.)
- **AC3.** A successful capture exits 0, prints the output path, writes the file, and the launch
  received `--no-zygote`. (Fails on today's script.)
- **AC4.** With no Playwright module resolvable from the current directory or the global root, the
  helper exits 3 and stderr names the module lookup.
- **AC5.** A launch error starting `browserType.launch: Executable doesn't exist` exits 3.
- **AC6.** The existing lean-flow AC-4 (exit 3 with no npx/node on PATH) still passes.
- **AC7.** Every plugin version is patch-bumped to the same value (review rule R1).

## Edge Cases

- `npm` missing or `npm root -g` failing: lookup uses the current directory only.
- A URL target (`http://…`) containing `install`: same rule as AC1, nothing matches text.

## Approach

One decision: a fake Playwright module in a temporary `node_modules` drives the tests, so no browser
is needed; it records the launch options and can crash, succeed or report a missing executable.
The inline Node script returns the exit code (0/1/3); bash only prints the bounded log.

File map:
- `plugins/specclaw/bin/specclaw-screenshot` — the fix.
- `plugins/specclaw/tests/run-screenshot-tests.sh` — new suite, AC1–AC5.
- `.github/workflows/ci.yml` — run the new suite next to lean-flow.
- `plugins/specclaw/CLAUDE.md` — one row in the test table.
- version files (`.claude-plugin/marketplace.json`, `plugins/*/.c*-plugin/plugin.json`) — AC7.
