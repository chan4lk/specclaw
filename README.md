<div align="center">

# 🦞 SpecClaw

### _"I have a proposal."_

**Spec-driven development for Claude Code and Codex.** Turn a plain-English idea into merged, production-ready code through a fully automated SDLC.

![SpecClaw — the "I have a proposal" SDLC workflow](docs/assets/specclaw-hero.png)

[![CI](https://github.com/chan4lk/specclaw/actions/workflows/ci.yml/badge.svg)](https://github.com/chan4lk/specclaw/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/chan4lk/specclaw?color=e11d48&label=release)](https://github.com/chan4lk/specclaw/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Claude Code](https://img.shields.io/badge/Claude%20Code-v2.1%2B-8b5cf6)](https://claude.com/claude-code)
[![Stars](https://img.shields.io/github/stars/chan4lk/specclaw?style=social)](https://github.com/chan4lk/specclaw/stargazers)
[![PRs welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)](CONTRIBUTING.md)

</div>

Just say **"I have a proposal"**. SpecClaw takes a change from idea to pull request (propose, plan, build, verify, pr) and keeps a short paper trail in your repo. Every change starts as a mock you can open in a browser, so you see the result before any code is written.

> **Try it:** `/plugin marketplace add chan4lk/specclaw`, `/plugin install specclaw@chan4lk`, `/specclaw:init`

## Install

Requires [Claude Code](https://claude.com/claude-code) v2.1 or later.

```
/plugin marketplace add chan4lk/specclaw
/plugin install specclaw@chan4lk
```

Add-ons from the same marketplace are installed only when you need them:

| Plugin | Adds | Install |
|---|---|---|
| `specclaw` | The lifecycle: init, propose, plan, build, verify, pr, status, archive. In Claude Code it also runs a mod: a changes pane (`/specclaw-pane`), a band above the prompt, a status line entry and a propose gate that warns on edits until a change is approved (see [plugins/specclaw/MOD.md](plugins/specclaw/MOD.md)) | `/plugin install specclaw@chan4lk` |
| `specclaw-bf` | Brownfield rebuilds: analyze, clarify, baseline, replay and rebuild a legacy app (`/specclaw-bf:bf-*`, see [docs/rebuild-workflow.md](docs/rebuild-workflow.md)) | `/plugin install specclaw-bf@chan4lk` |
| `specclaw-sync` | GitHub issues, Azure DevOps boards and PRs, Jira (`/specclaw-sync:*`) | `/plugin install specclaw-sync@chan4lk` |
| `specclaw-extras` | auto, loop, learn, patterns, context, author-spec, debug, renumber and the review panel (`/specclaw-extras:*`) | `/plugin install specclaw-extras@chan4lk` |
| `specclaw-dash` | Claude Code only: a `/dash` pane for the build, review and learning loops and token use per session and agent role, with an API-equivalent cost estimate, plus a band and a status line entry; its actions launch fleet runs, approve lessons, edit context caps and undo dismissed tips, each by running an existing command (see [plugins/specclaw-dash/README.md](plugins/specclaw-dash/README.md)) | `/plugin install specclaw-dash@chan4lk` |

All plugins share one version. When your config uses an add-on that is not installed, the session-start hook prints the install command.

**Codex:** `codex plugin marketplace add chan4lk/specclaw --sparse .agents/plugins`, then `codex plugin add specclaw@chan4lk`. In this checkout, Codex also finds the repo-local adapter at `.agents/skills/specclaw/`; invoke it with `$specclaw`.

## Quickstart

```
> /specclaw:init
  Creates .specclaw/ with flow: lean and a blank mock at .specclaw/mock/index.html.

> /specclaw:propose "screen a buyer name against sanction lists"
  Writes changes/001-…/change.md (problem + acceptance criteria) and draws the mock.
  Open .specclaw/mock/index.html#001-… and approve.

> /specclaw:plan 001-…
  Adds the fewest tasks that meet every criterion: UI first, then backend, then integration.

> /specclaw:build 001-…
  One commit per task, at most one test per criterion.

> /specclaw:verify 001-…
  Runs tests, then screenshots the app and the mock (Playwright) or asks you to compare by eye.

> /specclaw:pr 001-…
  Opens the GitHub PR with the change record staged.
```

Change 001 draws the whole app at low fidelity. Each later change edits only its own `<section data-change="…">` in the mock, so the mock always shows what is coming next.

## Lean and full flow

`flow: lean` (the default for new projects) keeps one file per change, `change.md`, and skips the review panel and code-review agents. Set `flow: full` in `.specclaw/config.yaml` for the older flow with `proposal.md`, `spec.md`, `design.md`, `tasks.md` and `verify-report.md`. A config with no `flow` key reads as `full`, so existing projects keep working.

## Project layout

```
.specclaw/
├── config.yaml        # flow, models, git strategy, integrations
├── STATUS.md          # dashboard
├── mock/index.html    # the living mock (lean)
└── changes/<NNN>-<slug>/change.md
```

Scripts in each plugin's `bin/` are on PATH while the plugin is installed. They read and write `.specclaw/` in your project and nothing inside the plugin install.

## Teaching mode (optional)

Off by default. When enabled, the lifecycle **explains while it builds** — for onboarding, upskilling,
or an unfamiliar stack. Companion to `/specclaw:learn`: that one records what the *machine* learned
(spec gaps, patterns); this one records what the *human* learned.

```bash
/specclaw:teach          # assess, show the plan, suggest how to start
```

Enable it in `.specclaw/config.yaml`:

```yaml
teach:
  enabled: true
  depth: "brief"      # minimal | brief | full
  gate_builds: true
```

A bare `/specclaw:teach` runs five steps:

1. **Show the whole stack** the change touches, as a table — libraries included, not just categories,
   with what each is for *in this project*
2. **Ask your level on every row** — (a) never used it / (b) theory only / (c) shipped with it /
   (d) deep — spot-checking (c)/(d) claims and correcting silently
3. **Show the level map back**, with what each level means for where your time goes
4. **Generate `knowledge/learning-plan.md`** — separate Learn (briefs, each tied to the task that
   needs it), Explain (decisions that are yours), PoC, and Implementation sections
5. **Suggest one concrete opening move**

Then each phase gains teaching behaviour:

| Phase | With teach mode |
|-------|-----------------|
| `propose` | Names the stack, asks your level per technology |
| `plan` | Design decisions become 2–4 scored options with costs; **you** choose, your reason is recorded verbatim in `design.md` |
| `build` | Gates each wave using an unfamiliar technology — a 3-minute brief, then one decision, then it builds without narration |
| `verify` | Asks for a prediction before revealing numbers (`depth: full`) |
| `pr` | Debriefs: every decision with alternatives and **what it cost**, and how you'd build it from scratch |

Two principles it enforces: **you make the decisions, the agent writes the code** — hand-typing
boilerplate teaches nothing, choosing between designs with the costs visible is the skill. And **one
artifact at a time** — documents are written at the step that needs them, never as a reading pile up
front, and every reply ends with exactly one next action.

**Syllabus guide (opt-in).** After the level map, teaching mode offers once to write a syllabus:
one chapter per concept you rated (a) or (b), each with a Mermaid diagram, worked examples,
common mistakes, self-check questions, and articles and videos verified in that session. It goes
to `docs/syllabus/` (`teach.syllabus_dir`), ready for GitHub Pages or any docs site.
`teach.syllabus: ask | always | never`; run `/specclaw:teach syllabus` to regenerate it.

**No cheatsheet library by design.** Concept briefs are generated from the recipe in
`references/teaching-mode.md` and cached per project under `.specclaw/knowledge/briefs/`. A file per
technology is a coverage promise no plugin can keep, and static files go stale while model knowledge
does not.

## Repository

This repo is the `chan4lk` marketplace: `.claude-plugin/marketplace.json` and `.agents/plugins/marketplace.json` list the four plugins under `plugins/`. Each plugin has `.claude-plugin/plugin.json`, `.codex-plugin/plugin.json`, `skills/`, `bin/` and `tests/`. CI runs every `tests/run-*-tests.sh` suite and the shellcheck gate.

## License

MIT. PRs welcome; see [CONTRIBUTING.md](CONTRIBUTING.md).
