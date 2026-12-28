#!/usr/bin/env bash
set -uo pipefail
# The AC6 race checks trust the fake API to let exactly one of two concurrent claims or creates win.
# A racy `mkdir` (uutils coreutils, Ubuntu 26.04) breaks that unless the stubs are serialized.
# shellcheck source=../lib/harness.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/harness.sh"
# shellcheck source=../lib/dispatch-env.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/dispatch-env.sh"
stub_cluster

JOB_DOC=$'kind: Job\nmetadata:\n  name: fleet-codex-x'
pair() {
  local r1=0 r2=0 p1 p2
  "$@" > /dev/null 2>&1 & p1=$!
  "$@" > /dev/null 2>&1 & p2=$!
  wait "$p1" || r1=$?
  wait "$p2" || r2=$?
  (( (r1 == 0) + (r2 == 0) == 1 ))
}
claim() { specclaw-azdo-issue claim "$SPECCLAW_DIR" "$CHANGE" fleet:dispatched fleet:refused; }
create() { kubectl -n specclaw-fleet create -f - <<<"$JOB_DOC"; }

claims_ok=1 creates_ok=1
for _ in $(seq 40); do
  reset_env; pair claim || claims_ok=0
  reset_env; pair create || creates_ok=0
done
one_claim() { (( claims_ok == 1 )); }
one_create() { (( creates_ok == 1 )); }
check "AC6 fake API: two concurrent claims of one change, exactly one wins (40 rounds)" one_claim
check "AC6 fake API: two concurrent creates of one Job, exactly one wins (40 rounds)" one_create
finish
