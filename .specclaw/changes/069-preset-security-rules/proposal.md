# Proposal: Security rules in the presets

**Created:** 2026-11-12
**Status:** 🟡 Draft

## Problem

The `base` preset applies to every project SpecClaw builds, but it has no security rules at all.
Only `nextjs` and `react-spa` mention security (an auth guard), and `dotnet`, `python` and `node`
say nothing. So during build, an agent gets no security guidance on most stacks, and none at all on
the real traps: over-posting in ASP.NET, `shell=True` and `pickle` in Python, prototype pollution and
`exec` in Node, open redirects and token storage on the web side.

## Proposed Solution

Two layers. `base.md` always applies first, so the general rules live there once and the stack
presets repeat none of them.

**1. `base.md` gets a `## Security` section** with short, checkable rules that hold on any stack:
secrets, input, injection, access, errors, logging, dependencies and crypto (slow salted password
hash, vetted libraries).

**2. Each stack preset gets a short `## Security` section** with only what is specific to that stack:

- **.NET:** endpoints require authorization by default and anonymous routes are listed; request DTOs
  never bind entities (over-posting); one exception handler returns `ProblemDetails`;
  `IHttpClientFactory`; explicit CORS origins, never `AllowAnyOrigin` with credentials.
- **Python:** every route has an auth `Depends`; Pydantic request models use `extra="forbid"`; no
  `shell=True`, `eval` or `pickle` on external data; `yaml.safe_load`; `httpx` with a timeout and TLS
  verification on.
- **Node:** an auth hook on the route group; Zod `.strict()` on body, query and params; no `exec`,
  `eval` or `new Function`; no merging untrusted objects (prototype pollution); explicit CORS
  origins; rate limits on auth routes.
- **Next.js:** the `server-only` package on server modules; auth cookies `httpOnly`, `secure`,
  `sameSite`; redirect only to local paths; a Content-Security-Policy and security headers in
  `next.config`; no `dangerouslySetInnerHTML` with unsanitised data.
- **React SPA:** no tokens in `localStorage` (the server sets cookies `httpOnly` and `sameSite`); the
  login return path must be a local path; no secrets in `VITE_*` variables; no
  `dangerouslySetInnerHTML` with unsanitised data and no user-supplied URLs in `href`.

Each preset stays under the 60-line limit. A test fails if a preset loses its Security rules or one
of its required rules.

**3. Auth-flow and URL rules, from a pen test.** A penetration test of a project built with SpecClaw found flaws that
no rule covered: a dev bypass that returned a one-time code, other sessions surviving logout, sign-up answering
differently for existing accounts, no cap on failed code attempts, a URL allowlist checked by substring, and a proxy
setting that let a spoofed `X-Forwarded-For` reset rate limits. Base gets five rules (Sessions, Enumeration, Codes,
DevFlags, Urls) and the Node preset one (Proxy). They are stack-agnostic except Proxy.

**4. The review rule packs check the same things, including these.** `specclaw-review` rules are what the reviewer checks
after build. `plugins/specclaw-review/review-rules/` gets matching security rules, so the reviewer checks
what the builder was told: base B13-B15 (access control, error leaks, password storage) and, per stack,
authorization, input binding, CORS, redirects, token storage and the other traps above. Rules that already
exist there (B8, DN5, ND3, PY4, RS4, NX1, NX2) are not repeated. Each rule carries a severity. A test fails
if a pack loses one of its security rules.

## Scope

### In Scope
- A `## Security` section in `presets/base.md` and in each of the five stack presets (`nextjs` and
  `react-spa` extend their existing Auth guard section, they do not replace it).
- Tests that every one of them keeps its required rules.
- Security rules in the six `specclaw-review` rule packs, and a test that each pack keeps them.
- One patch version bump for the whole change.

### Out of Scope
- The `code-reviewer` agent.
- Pen-test style checks after build, and security scanners at verify.

## Impact

- **Size:** bounded (alters six preset files, six review rule packs and two test files)
- **Files affected:** 14 (estimated) plus the version files
- **Complexity:** small
- **Risk:** low

Size waiver: 2026-12-08 — specclaw/security stacks 069, 070 and 072 on one branch, and the size cap counts the whole branch against main (715 lines), not this change alone. Each change on its own is under the cap.
