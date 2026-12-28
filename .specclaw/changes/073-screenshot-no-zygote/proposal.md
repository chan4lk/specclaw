# Proposal: specclaw-screenshot works inside container sandboxes

**Created:** 2026-12-27
**Status:** ✅ Approved

## Problem

`specclaw-screenshot` runs `npx --no-install playwright screenshot`. The Playwright command-line tool
launches Chromium without `--no-zygote`. Inside a container sandbox that refuses `capget`/`capset`,
Chromium's zygote crashes ("Error: Target crashed", exit 1). This was proven on a hosted agent
sandbox: Playwright 1.66.1 and Chromium build 1260 were installed and matched, so it was neither a
missing browser nor a version mismatch.

The helper then hides the crash in two ways:
1. Its "unavailable" regex matches `install` or `not found` anywhere in the log. A page path such as
   `/workspace/install-guide/index.html` turns a crash into exit 3 "playwright unavailable", and
   verify falls back to "compare by eye" for a sandbox that has Playwright.
2. On exit 3 it prints only the log's first line, so the real error is never seen.

A short Node script using the same Playwright module with `chromium.launch({args:['--no-zygote']})`
wrote the PNG in the same sandbox.

## Proposed Solution

All in `plugins/specclaw/bin/specclaw-screenshot`; the command line stays
`specclaw-screenshot <url|path[#anchor]> <out.png>` with the same exit codes.

1. Take the screenshot through Playwright's Node API (an inline Node script) instead of the CLI:
   `chromium.launch({ args: ['--no-zygote'] })`, a 1280×800 viewport (as today), `goto`, `screenshot`.
   Playwright already passes `--no-sandbox` by default, which `--no-zygote` needs; nothing else is added.
   The module is resolved from the current directory first, then the global npm root, so it finds
   the same installs `npx --no-install` found (`playwright`, then `@playwright/test`).
2. Exit 3 only when Playwright is truly absent, decided in Node from the structure of the failure,
   never by matching log text: `node` is not on PATH, the module does not resolve, or
   `chromium.launch` reports that the browser executable is not installed.
3. On any failure, print the whole log to stderr, bounded to its first 80 lines.

## Scope

### In Scope
- `plugins/specclaw/bin/specclaw-screenshot`.
- A new test suite `plugins/specclaw/tests/run-screenshot-tests.sh`, wired into CI next to the
  lean-flow suite. It uses a fake Playwright module, so no browser is needed: a path containing
  `install` that crashes gives exit 1 not 3; the full log reaches stderr; the launch gets
  `--no-zygote`; a missing module gives exit 3.
- The test table in `plugins/specclaw/CLAUDE.md`.

### Out of Scope
- New flags (full page, viewport size). The helper has none today.
- Other browsers, or the `specclaw-bf` e2e runner.
- Changing verify's exit-code handling.

## Impact

- **Size:** bounded (spike / bounded / architectural)
- **Files affected:** 4 (estimated)
- **Complexity:** small (small / medium / large)
- **Risk:** low (low / medium / high)

## Open Questions

- The brief for this change said exit 3 only on module resolution failure. A missing browser binary
  (`browserType.launch: Executable doesn't exist`) is also kept as exit 3, detected from the launch
  error rather than log text, because today it gives exit 3 and verify's "compare by eye" fallback
  depends on it. Drop it if exit 1 is preferred.

---

**To proceed:** Review this proposal and approve to begin planning.
