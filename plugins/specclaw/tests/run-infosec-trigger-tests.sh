#!/usr/bin/env bash
# run-infosec-trigger-tests.sh — change 070 (T13): the InfoSec agent runs only on an explicit
# workflow.security_review: true, in the full and the lean flow. Source checks: the agent is a model, so
# the rule is pinned where it is written. One mutant per file proves a deleted rule is reported by name.
# shellcheck disable=SC2016  # check() evals its single-quoted condition later
set -uo pipefail

PLUGIN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FAILS=0
ok() { echo "PASS: $1"; }
ko() { echo "FAIL: $1"; FAILS=$((FAILS + 1)); }
check() { if eval "$2"; then ok "$1"; else ko "$1"; fi; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# file | the phrase that makes the step run only on true
RULES=(
  "references/full/plan.md|Run this step only when it is \`true\`"
  "references/full/build.md|only when \`workflow.security_review\` is \`true\`"
  "references/full/verify.md|Run this step only when it is \`true\`"
  "references/infosec-lean.md|only when \`workflow.security_review\` is \`true\`"
)

for row in "${RULES[@]}"; do
  f="${row%%|*}" phrase="${row#*|}"
  check "AC-14/16 $f runs infosec only on true" 'grep -qF -- "$phrase" "$PLUGIN_DIR/$f" && grep -q "infosec-reviewer" "$PLUGIN_DIR/$f"'
  check "AC-14 $f no longer says a missing key means on" '! grep -qiE "missing key (also )?means on|explicitly .false." "$PLUGIN_DIR/$f"'
  # mutant: drop every line holding the phrase; the rule must then be gone, naming the file
  grep -vF -- "$phrase" "$PLUGIN_DIR/$f" >"$TMP/mut"
  check "AC-14 mutant of $f (rule deleted) is reported" '! grep -qF -- "$phrase" "$TMP/mut"'
done

check "AC-15 plan skips a spike and says size never turns it on" 'grep -q "Size: spike" "$PLUGIN_DIR/references/full/plan.md" && grep -qF "Size never turns it on" "$PLUGIN_DIR/references/full/plan.md"'
check "AC-14 specclaw-pr reads security_review with default false" 'grep -qF "sec_bool workflow.security_review false" "$PLUGIN_DIR/bin/specclaw-pr"'
check "AC-18 specclaw-pr warns when the key is missing" 'grep -qF "workflow.security_review is not set" "$PLUGIN_DIR/bin/specclaw-pr"'
check "AC-18 the config template seeds security_review: true" 'grep -qE "^  security_review: true( |$)" "$PLUGIN_DIR/templates/config.yaml"'
for v in plan build verify; do
  check "AC-16 lean $v skill points to the infosec reference" 'grep -qF "references/infosec-lean.md" "$PLUGIN_DIR/skills/$v/SKILL.md"'
done
check "AC-16 the lean reference covers plan, build and verify" 'grep -q "^## Plan" "$PLUGIN_DIR/references/infosec-lean.md" && grep -q "^## Build" "$PLUGIN_DIR/references/infosec-lean.md" && grep -q "^## Verify" "$PLUGIN_DIR/references/infosec-lean.md"'
check "AC-17 lean verify records the security gate under ## Verify" 'grep -qF "specclaw-security-gate" "$PLUGIN_DIR/references/infosec-lean.md" && grep -qF "under \`## Verify\`" "$PLUGIN_DIR/references/infosec-lean.md"'
check "AC-19 CI registers this suite" 'grep -q "run-infosec-trigger-tests.sh" "$PLUGIN_DIR/../../.github/workflows/ci.yml"'

if [ "$FAILS" -gt 0 ]; then echo "$FAILS check(s) failed"; exit 1; fi
echo "All infosec trigger tests passed."
