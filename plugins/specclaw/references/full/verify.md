# specclaw verify

**Optional plugins:** `specclaw-gh-sync`, `specclaw-azdo-*` and `specclaw-jira-issue` come from specclaw-sync, and `specclaw-party` from specclaw-extras. Skip any step whose command is not on PATH (`command -v`).

**First, run** `specclaw-ensure-init .specclaw` — idempotently creates `.specclaw/` if it doesn't exist (silent if already initialized; auto-inits using the current directory's basename as the project name).

Validate that the implementation satisfies the spec.

## Step 0 — Validate

Open a phase span first, and close it when the report is written — `|| true` on both, so a broken
stopwatch can never fail a verification:

```bash
specclaw-timer start .specclaw <change> "verify-$(date -u +%s)" --kind phase --label verify || true
```

Pass `--change .specclaw:<change>` to every `specclaw-run-long` invocation in Step 2 so the
test/lint/build minutes — which is where verification's wall-clock actually goes — land in the same
ledger instead of being read for pass/fail and discarded.

```bash
specclaw-validate-change .specclaw <change> verify
```

If it fails (tasks not all complete), report and stop.

**Acquire the concurrency lock (change 038):** `specclaw-change-lock .specclaw acquire <change> --phase verify`. If it refuses (a live or unexpired-stale lock from another plan/build/verify/pr dispatch on this change), report its stderr message and stop — do not proceed to Step 1. Deliberately **not** inside `specclaw-verify collect` itself: `collect` is also used standalone as a read-only evidence dump, and turning it into a lock-acquiring call would make a read-only inspection claim exclusive access. The lock is released at Step 5, below — best-effort, so it is never held past a verify run for any reason.

**If `.specclaw/context.md` exists**, read it before evaluating — the verifier must check that the implementation respects the project's coding rules, patterns, and constraints documented there, in addition to the spec's acceptance criteria.

## Step 1 — Collect evidence

```bash
specclaw-verify collect .specclaw <change>
```

Gathers acceptance criteria from `spec.md`, current contents of changed files, and configured lint/build/test command results — run in that order — followed by the e2e tier when configured.

### E2E tier (`build.e2e_command` + `verify.e2e`)

`build.e2e_command` is the slow tier (browser/e2e); `build.test_command` stays the fast tier. `verify.e2e` decides when the slow tier runs:

| Policy | Behaviour |
|--------|-----------|
| `last` (default) | Run e2e only after `lint_command`, `build_command` and `test_command` all pass. An unset fast-tier command is vacuously passing. |
| `skip` | Never run e2e. |
| `always` | Run e2e even when an earlier gate failed. |

An absent `verify.e2e` means `last`; an unrecognised value warns on stderr and falls back to `last`.

When the e2e command does run, `collect` brackets it: it takes a browser slot (`specclaw-browser-lock acquire`), passes the command through `specclaw-browser-lock wrap` — which adds `--workers=1` for Playwright, one sequential `--project=` invocation per `verify.playwright.projects` entry, and a `MemoryMax=<verify.playwright.max_memory_mb>M` scope when `systemd-run` is usable — runs the wrapped string, then releases the slot. The slot is released even when the command fails or the run is interrupted. When `systemd-run` is unusable, `wrap` warns and the command runs uncapped.

When any of these keys is present, `collect` adds three fields to the payload:

- **`e2e_output`** — the e2e command's capped output, or an explicit reason string when it did not run.
- **`e2e_state`** — one of `passed`, `failed`, `skipped_policy`, `skipped_gate_failure`, `not_configured`.
- **`e2e_memory_limited`** — `true` only when the e2e command exited `137` (SIGKILL) **while a memory cap was actually applied**. An exit `137` with no cap in force (`systemd-run` unusable, or no browser-lock) leaves this `false`, because the kill cannot be attributed to a specclaw cap.

With none of the keys present, the payload is unchanged from before the e2e tier existed.

**Report a skip as a skip — never as a pass.** `e2e_state` is the authority, not `e2e_output`:

- `passed` is the *only* state that may be reported as e2e passing.
- `skipped_policy`, `skipped_gate_failure` and `not_configured` mean **e2e evidence does not exist**. Say so explicitly in `verify-report.md` (e.g. "E2E: skipped — `verify.e2e=last`, lint gate failed; no e2e evidence"), and do not mark an acceptance criterion that depends on e2e evidence as met. If an AC can only be proven by the e2e suite, a skipped e2e makes that AC unverified, which caps the verdict at PARTIAL.
- `e2e_memory_limited: true` must be reported as **the memory limit was exceeded**, naming the cap that `e2e_output` quotes (e.g. "E2E: memory limit exceeded — killed by SIGKILL under cap 4096M"). Never call it a flaky, transient or generic test failure, and never suggest a re-run as the fix: raise `verify.playwright.max_memory_mb`, cut `verify.playwright.max_browsers`, or split `verify.playwright.projects`.
- `e2e_memory_limited: false` with `e2e_state: failed` is an ordinary failure — report it from `e2e_output` on its own terms. An exit `137` here means the process was killed with no specclaw cap in force (host OOM killer or an external kill); say that, and do not name a cap.

### Size cap

```bash
specclaw-verify size .specclaw <change>
```

Counts production lines added and deleted against the merge-base with the base branch, leaving out tests (`test/`, `tests/`, `spec/`, `specs/`, `__tests__/`, `testdata/` and the usual test file names, ignoring case; CamelCase names such as `FooTest.java`, `FooSpec.scala` and `src/integrationTest/` match case-sensitively, so `latest.ts` still counts), `.specclaw/`, lockfiles, generated files and the `pr.size_exclude` globs. Exit 1 means it is over `pr.size_cap` (default 400, `0` = off) and the proposal has no `Size waiver: <reason>` line: the verdict is FAIL. Exit 2 means it could not count (no base branch, no merge-base with it, a malformed `pr.size_cap`, or git failed; the line says which); that is also a FAIL until it can, never a pass. The exact exclusion list is the `test` and `other` groups of `lib/non-production-paths.txt`; that default is fixed, and a project extends it for its own test layout (`conftest.py`, `e2e/`, ...) with `pr.size_exclude`. Over half the cap it suggests a split. Put its one line in the verify report.

**Split parts.** A change shipped as sequential PRs (part k builds on part k-1's head) is measured part by part. Each part after the first puts one line in its `tasks.md` (or `change.md` in the lean flow): `Split: part <k> of <N>, base <ref>`, where `<ref>` is the previous part's head (a sha or branch). `size` then counts against that commit, and its line names it (`… for part 2 of 3, against <ref> @ <sha>`). The cap and the waiver rule apply to the part's own diff. It exits 2, never falling back to the base branch, when the line does not parse, k is not 1..N, there is more than one Split line, or `<ref>` does not resolve to a commit or is not an ancestor of HEAD. Part 1 needs no line. Tasks that later parts build are marked `[>]` with `Deferred-Reason: part <j> of <N>`; `specclaw-validate-change … verify` leaves `[>]` tasks out of the incomplete count.

### File length

```bash
specclaw-file-length .
```

Fails on a production source file longer than `quality.file_length_max` (default 500, `0` = off, which it says on stderr). Source means a code extension, or no extension and a `#!` first line; markdown, docs and data are not checked. Production leaves out the size cap's paths, `pr.size_exclude` and vendored or generated code (the `length` group of `lib/non-production-paths.txt`); `quality.file_length_tests: true` checks tests too. Exit 1: name each `violations` entry with its `lines`; the verdict is FAIL. A file in `.specclaw/gate-baseline.json` passes while it is no longer than its recorded `lines` (`baseline.baselined`); longer, it fails with `baseline_lines`. An entry in `baseline.stale` passes. Exit 2 (a bad config value, no git work tree, an untrusted baseline) is a FAIL. Files already over the limit when a project adopts it are recorded once with `specclaw-file-length . --write-baseline`, committed and reviewed in the diff; never re-run it to let a file grow.

## Step 2 — Build verify context

```bash
specclaw-verify-context .specclaw <change>
```

Constructs the verification agent's context payload from the evidence and the Verify Agent prompt template (in `$CLAUDE_PLUGIN_ROOT/references/agent-prompts.md`).

## Step 3 — Spawn verify agent

Spawn a verification agent using the context payload from Step 2. Use the model from `config.yaml` `models.review` (default: `anthropic/claude-sonnet-4-5`). Wait for completion.

## Step 3.5 — Code review (conditional)

Read `workflow.code_review` from `.specclaw/config.yaml`. If `false` or not set, skip this step entirely (no output, no error).

If `true`:
1. Read `.specclaw/changes/<change>/design.md` — use empty string if absent.
2. Read `.specclaw/changes/<change>/tasks.md` — use empty string if absent.
3. Spawn the `code-reviewer` agent using the model from `config.yaml` `models.review` (default: `anthropic/claude-sonnet-4-6`). Pass: changed files content (from Step 1), spec content, design content, tasks content, change name.
   **Also pass the per-task reviews when `.specclaw/changes/<change>/reviews/` exists**, with the instruction: *these findings are already recorded — do not repeat them.* Two seats billing twice for one finding is how a reviewer's output starts being skimmed, and the whole-change pass is the one that must stay worth reading.
4. Write the agent's output to `.specclaw/changes/<change>/review-report.md` (overwrite if exists).
4b. **When `.specclaw/changes/<change>/reviews/` exists**, add one line per task to the verify-report:
   `- T5 — PASS` / `- T7 — WARN(2)` / `- T9 — BLOCK→retry (resolved on attempt 2)`. The per-task
   verdicts are where a wave-1 defect was caught or missed, and a report that omits them makes the
   gate's value unmeasurable — which is exactly the question `build.task_review`'s default is waiting
   on.
5. Extract the verdict line from `review-report.md` and append a one-line summary to the verify-report that will be written in Step 4:
   `**Code Review:** <verdict> — <N findings: X BLOCK, Y WARN, Z NOTE>`

## Step 3.52 — InfoSec review (conditional)

Read `workflow.security_review` from `.specclaw/config.yaml`. Run this step only when it is `true`. If it is `false` or missing, skip this step entirely (no output, no error). It is independent of `workflow.code_review`.

Otherwise:
1. Delete any existing `security-report.md`, then spawn the `infosec-reviewer` agent using the model from `config.yaml` `models.review`. Pass: the mode `verify`, changed files content (from Step 1), spec content, tasks content, `security-requirements.md` and the `security/` notes when they exist, change name, and the security rules: the `## Security` sections from `specclaw-presets` and, when `specclaw-review` is installed, the security rules from `specclaw-review rules`.
2. The agent writes `.specclaw/changes/<change>/security-report.md` itself. Confirm the file exists and has a `**Verdict:**` line. If the agent errored, or the file or the verdict line is missing, append `**InfoSec Review:** NOT RUN — <reason>` to the verify-report and skip the rest of this step.
3. Extract the verdict line and append one line to the verify-report that Step 4 writes:
   `**InfoSec Review:** <verdict> — <N findings: X BLOCK, Y WARN, Z NOTE>`, adding `; <U> of <S> security requirements unmet` when `security-requirements.md` exists. A `NOT_RUN` verdict is written as `**InfoSec Review:** NOT RUN — <note>`.
4. Run `specclaw-security-gate .specclaw <change>` and append one line to the verify-report: `**Security gate:** <clear | N unwaived BLOCK | not run>` (exit 0 → clear, exit 1 → count its lines starting with `unwaived`, any other exit → not run). Waivers live in `security-waivers.md` beside the report.

It is advisory: the verdict never changes the overall verify verdict, and `specclaw-loop` does not read `security-report.md`. The gate is advisory here too; the block happens in `/specclaw:pr` when `workflow.security_review_block` is `true`.

## Step 3.55 — Local review loop (specclaw-review add-on, conditional)

Run this only when `command -v specclaw-review` succeeds. Run the loop from the
`specclaw-review:review` skill until `specclaw-review verdict --change <change>` exits 0. Append its one-line
output to the verify-report. A non-zero verdict caps the overall verdict at FAIL. The loop uses the project's
own rulebook (`specclaw-review rules`), which is what the PR is judged by. Step 3.5's generic review does not
use it.

When `specclaw-review` is not installed, run `specclaw-suggest .specclaw review` and show any line it prints,
at most once per session; if the user says no, run `specclaw-suggest .specclaw --dismiss review`.

## Step 3.6 — Split changes

If `spec.md` has a `## Dependency Bypass`, `## Item Split` or `## Resumes Split` section, the specclaw-bf plugin's `references/carry-through.md` (Verify) applies here.

## Step 4 — Save report

Save the agent's output as `.specclaw/changes/<change>/verify-report.md`. If Step 3.5 ran, append the code review summary line from Step 3.5 to the end of this report.

## Step 5 — Update status

Extract the verdict (PASS, FAIL, or PARTIAL) from the report, then:

```bash
specclaw-verify update-status .specclaw <change> <verdict>
specclaw-update-status .specclaw
```

## Step 6 — External tracker sync (if enabled)

GitHub:
```bash
specclaw-gh-sync comment .specclaw <change> "<verdict summary>"
```

Azure Boards (if `azdo.boards.sync: true`):
```bash
specclaw-azdo-issue comment .specclaw <change> "Verify <verdict>: <verdict summary>"
```

Jira (if `jira.enabled: true`):
```bash
specclaw-jira-issue comment .specclaw <change> "Verify <verdict>: <verdict summary>"
```

On a **PASS** only, also move the card to the review column:
```bash
specclaw-jira-issue transition .specclaw <change> verify
```
Leave a FAIL or PARTIAL where it is — the work is still in progress, and the comment above already records the verdict.

## Step 7 — Notify

Send verification results via the configured notification channel.

## Verifier guardrails

`/specclaw:verify` is the explicit goal-check loop called out by **Rule 4 (Goal-Driven Execution)** in `references/agent-guardrails.md`: each acceptance criterion in `spec.md` is a success criterion the verify agent loops against. Tests are one form of goal-check, but ACs are the ground truth.

## Auto-verify

When `automation.auto_verify: true`, `/specclaw:build` automatically triggers verification on success.

## Remediation

When `loop.enabled: true` (the default), remediation is automated by `/specclaw-extras:loop`: the failed gates are fed back as a structured failure record, a fix agent makes the smallest diff to turn them green, and the whole change is re-verified — repeating until PASS or a guardrail (cap / no-progress / regression / oscillation) halts and escalates.

When `loop.enabled: false`, remediation is manual. If verdict is FAIL or PARTIAL:
1. List the failed acceptance criteria.
2. Suggest creating remediation tasks targeting the gaps.
3. The user can re-plan just the failed criteria or manually fix and re-verify.

## Teaching mode (if `teach.enabled: true`)

Check with `specclaw-teach .specclaw status`. When `depth: full`, ask for a **prediction before revealing any number**:

> "Sustained 150 rps across 4 shards — what p95 do you expect?"

Then compare explicitly and log it:

```bash
specclaw-teach .specclaw <change> log prediction "Predicted <x>; measured <y>; gap = <cause>"
```

A wrong prediction is the most valuable event in the change — it marks exactly where the user's mental model diverges from the system. It costs fifteen seconds; never skip it to save time.
