#!/usr/bin/env bash
# run-memory-parallelism-tests.sh — regression suite for the two cooperative
# concurrency helpers added by the `memory-aware-parallelism` change.
#
# Locks in:
#   specclaw-parallel-budget (FR1–FR3):
#     AC1: MemAvailable=2500MB, min_free=1024, per_agent=1024, tasks=3 -> 1.
#     AC2: no build.memory block -> parallel_tasks (3), proving opt-in.
#     AC3: extreme memory pressure clamps to >=1 (never 0/negative).
#     Edge: per_agent_mb=0 -> no divide-by-zero, falls back to parallel_tasks.
#   specclaw-browser-lock (FR5–FR7, NFR3):
#     AC4: acquire up to max returns slots; status N/N; over-cap acquire with a
#          short timeout fails open (exit 0, warns, prints `none`).
#     AC5: dead-PID slot is reclaimed on the next acquire (fast, no full wait).
#     AC6: release frees a slot; status reflects held/max; re-acquire reuses it.
#     078: racing acquirers on one slot: exactly one holder per round, with
#          uutils mkdir's exists()/mkdir(2) window held open by a shim.
#
# The budget reads MemAvailable from SPECCLAW_MEMINFO_PATH (defaults to
# /proc/meminfo) so it can be fed a deterministic fixture here.
#
# Plain bash + coreutils (perl for the race start gate) — no jq/bats/npm. Run from anywhere:
#   bash plugins/specclaw/tests/run-memory-parallelism-tests.sh
# Exits non-zero if any case fails.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="$(cd "$SCRIPT_DIR/../bin" && pwd)"

BUDGET="$BIN_DIR/specclaw-parallel-budget"
LOCK="$BIN_DIR/specclaw-browser-lock"

for b in "$BUDGET" "$LOCK"; do
  if [[ ! -f "$b" ]]; then
    echo "FATAL: missing bin script: $b" >&2
    exit 2
  fi
done

WORK="$(mktemp -d)"
# Track any sleeper PIDs we spawn to hold slots so they never outlive the suite.
SLEEPERS=()
# shellcheck disable=SC2329  # invoked indirectly via the EXIT trap below.
cleanup() {
  local p
  for p in "${SLEEPERS[@]:-}"; do
    [[ -n "$p" ]] && kill "$p" 2>/dev/null || true
  done
  rm -rf "$WORK"
}
trap cleanup EXIT

PASS=0
FAIL=0
pass() { echo "PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "FAIL: $1"; FAIL=$((FAIL + 1)); }

# assert_eq <label> <expected> <actual>
assert_eq() {
  local label="$1" expected="$2" actual="$3"
  if [[ "$actual" == "$expected" ]]; then
    pass "$label (= '$actual')"
  else
    fail "$label (expected '$expected', got '$actual')"
  fi
}

# Write a meminfo fixture reporting <mb> MemAvailable, echo its path.
# Usage: make_meminfo <specclaw_dir> <mb>
make_meminfo() {
  local mb="$2" path="$1/meminfo"
  {
    printf 'MemTotal:       %d kB\n' $(( mb * 1024 * 2 ))
    printf 'MemFree:        %d kB\n' $(( mb * 1024 / 2 ))
    printf 'MemAvailable:   %d kB\n' $(( mb * 1024 ))
  } > "$path"
  echo "$path"
}

echo "=== specclaw memory-aware-parallelism regression suite ==="
echo "bin:  $BIN_DIR"
echo "work: $WORK"
echo

# ─────────────────────────────────────────────────────────────────────────────
# specclaw-parallel-budget
# ─────────────────────────────────────────────────────────────────────────────

echo "--- Case 1 (AC1): budget = floor((2500-1024)/1024) clamped to tasks=3 -> 1 ---"
b1="$WORK/budget-ac1"
mkdir -p "$b1"
cat > "$b1/config.yaml" <<'EOF'
build:
  parallel_tasks: 3
  memory:
    min_free_mb: 1024
    per_agent_mb: 1024
EOF
mem1="$(make_meminfo "$b1" 2500)"
out="$(SPECCLAW_MEMINFO_PATH="$mem1" "$BUDGET" "$b1")"
assert_eq "AC1 budget under 2500MB" "1" "$out"
echo

echo "--- Case 2 (AC2): no build.memory block -> parallel_tasks (3), opt-in ---"
b2="$WORK/budget-ac2"
mkdir -p "$b2"
cat > "$b2/config.yaml" <<'EOF'
build:
  parallel_tasks: 3
EOF
# Even with a tight fixture, absence of the memory block means NO gating.
mem2="$(make_meminfo "$b2" 1200)"
out="$(SPECCLAW_MEMINFO_PATH="$mem2" "$BUDGET" "$b2")"
assert_eq "AC2 opt-in returns parallel_tasks" "3" "$out"
echo

echo "--- Case 3 (AC3): extreme memory pressure clamps to >=1 ---"
b3="$WORK/budget-ac3"
mkdir -p "$b3"
cat > "$b3/config.yaml" <<'EOF'
build:
  parallel_tasks: 3
  memory:
    min_free_mb: 1024
    per_agent_mb: 1024
EOF
# MemAvailable below min_free -> raw budget negative; must clamp to 1, never <=0.
mem3="$(make_meminfo "$b3" 500)"
out="$(SPECCLAW_MEMINFO_PATH="$mem3" "$BUDGET" "$b3")"
assert_eq "AC3 clamp under extreme pressure" "1" "$out"
echo

echo "--- Case 4 (edge): per_agent_mb=0 -> no divide-by-zero, falls back ---"
b4="$WORK/budget-edge0"
mkdir -p "$b4"
cat > "$b4/config.yaml" <<'EOF'
build:
  parallel_tasks: 3
  memory:
    min_free_mb: 1024
    per_agent_mb: 0
EOF
mem4="$(make_meminfo "$b4" 2500)"
out="$(SPECCLAW_MEMINFO_PATH="$mem4" "$BUDGET" "$b4")"; rc=$?
assert_eq "edge per_agent_mb=0 falls back to parallel_tasks" "3" "$out"
if [[ "$rc" -eq 0 ]]; then
  pass "edge per_agent_mb=0 exits 0 (no crash)"
else
  fail "edge per_agent_mb=0 exits 0 (rc=$rc)"
fi
echo

# ─────────────────────────────────────────────────────────────────────────────
# specclaw-browser-lock — use a short timeout so the fail-open path is fast.
# ─────────────────────────────────────────────────────────────────────────────

echo "--- Case 5 (AC4): acquire up to max, status N/N, over-cap fails open ---"
l1="$WORK/lock-ac4"
mkdir -p "$l1"
cat > "$l1/config.yaml" <<'EOF'
verify:
  playwright:
    max_browsers: 2
EOF
# Hold both slots with live PIDs (background sleepers). The helper stamps its
# OWN pid on acquire, so to keep slots live independently we claim the slot dirs
# directly with sleeper PIDs — matching the on-disk format the helper reads.
pool="$l1/.locks/playwright"
mkdir -p "$pool"
sleep 300 & p1=$!; SLEEPERS+=("$p1")
sleep 300 & p2=$!; SLEEPERS+=("$p2")
mkdir -p "$pool/slot-1" "$pool/slot-2"
echo "$p1" > "$pool/slot-1/pid"
echo "$p2" > "$pool/slot-2/pid"

status="$("$LOCK" "$l1" status)"
assert_eq "AC4 status reflects full pool" "2/2" "$status"

# Over-cap acquire with a short timeout must fail open: exit 0, print `none`, warn.
start=$SECONDS
out="$(SPECCLAW_BROWSER_LOCK_TIMEOUT=1 "$LOCK" "$l1" acquire 2>"$WORK/ac4.err")"; rc=$?
elapsed=$(( SECONDS - start ))
assert_eq "AC4 over-cap prints none" "none" "$out"
if [[ "$rc" -eq 0 ]]; then
  pass "AC4 over-cap exits 0 (fail-open)"
else
  fail "AC4 over-cap exits 0 (rc=$rc)"
fi
if grep -qi "timed out" "$WORK/ac4.err"; then
  pass "AC4 over-cap warns on timeout"
else
  fail "AC4 over-cap warns on timeout (stderr: $(cat "$WORK/ac4.err"))"
fi
if [[ "$elapsed" -le 5 ]]; then
  pass "AC4 over-cap returns within bounded timeout (${elapsed}s)"
else
  fail "AC4 over-cap returns within bounded timeout (${elapsed}s)"
fi
echo

echo "--- Case 6 (AC5): dead-PID slot reclaimed on next acquire, no full wait ---"
l2="$WORK/lock-ac5"
mkdir -p "$l2"
cat > "$l2/config.yaml" <<'EOF'
verify:
  playwright:
    max_browsers: 2
EOF
pool2="$l2/.locks/playwright"
mkdir -p "$pool2/slot-1" "$pool2/slot-2"
# slot-1 held by a live sleeper; slot-2 stamped with a guaranteed-dead PID.
sleep 300 & p3=$!; SLEEPERS+=("$p3")
echo "$p3" > "$pool2/slot-1/pid"
# Spawn+reap a process to obtain a PID that is certainly not alive.
sleep 0 & dead=$!; wait "$dead" 2>/dev/null || true
echo "$dead" > "$pool2/slot-2/pid"

start=$SECONDS
# Long timeout on purpose: reclaim must succeed FAST, well before it.
out="$(SPECCLAW_BROWSER_LOCK_TIMEOUT=30 "$LOCK" "$l2" acquire 2>/dev/null)"; rc=$?
elapsed=$(( SECONDS - start ))
assert_eq "AC5 reclaims dead slot-2" "slot-2" "$out"
if [[ "$rc" -eq 0 ]]; then
  pass "AC5 acquire exits 0"
else
  fail "AC5 acquire exits 0 (rc=$rc)"
fi
if [[ "$elapsed" -le 5 ]]; then
  pass "AC5 reclaim is fast, no full timeout wait (${elapsed}s)"
else
  fail "AC5 reclaim is fast, no full timeout wait (${elapsed}s)"
fi
# Release what we reclaimed so the pool is clean.
"$LOCK" "$l2" release slot-2 2>/dev/null || true
echo

echo "--- Case 6b (AC6): release frees a slot; status reflects held/max; re-acquire reuses it ---"
l3="$WORK/lock-ac6"
mkdir -p "$l3"
cat > "$l3/config.yaml" <<'EOF'
verify:
  playwright:
    max_browsers: 2
EOF
# Hold slot-1 with a live sleeper so `status` observes a live-PID slot. (acquire
# stamps the process that runs it; via command substitution that process exits
# immediately, so we stamp a long-lived PID directly — matching the on-disk
# format the helper reads — to exercise the held/free transition deterministically.)
pool3="$l3/.locks/playwright"
mkdir -p "$pool3/slot-1"
sleep 300 & p4=$!; SLEEPERS+=("$p4")
echo "$p4" > "$pool3/slot-1/pid"
assert_eq "AC6 status with slot-1 held" "1/2" "$("$LOCK" "$l3" status)"

# release frees it; status drops to 0/2.
"$LOCK" "$l3" release slot-1 2>/dev/null || true
assert_eq "AC6 status after release" "0/2" "$("$LOCK" "$l3" status)"

# Re-acquire must reuse the freed slot-1 (lowest free id).
slot="$("$LOCK" "$l3" acquire 2>/dev/null)"
assert_eq "AC6 re-acquire reuses slot-1" "slot-1" "$slot"
"$LOCK" "$l3" release slot-1 2>/dev/null || true
echo

# 078 — racing acquirers on one slot: exactly one holder. 8 acquirers per round,
# 40 rounds, one pass each (timeout 0). Each is sourced in a subshell, so the
# slot's pid ($$) is this live suite shell: a subprocess's own pid dies when it
# exits and its slot reads as stale (learnings L8).
# The race: uutils coreutils 0.10.0 `mkdir` (Ubuntu 26.04) checks exists(), then
# calls mkdir(2) and takes EEXIST on a directory as success, so two creates that
# both pass the check both win. That window is microseconds and racer start
# jitter is milliseconds, so a plain race hits it in a few rounds per hundred.
# The shim below is that mkdir with the window held open: the flock(2) gate sits
# between the check and mkdir(2), so every racer that reaches the claim before
# the gate opens is inside the window together. The shim marks each racer that
# attempts a claim, and every round must show 8: a racer that never reached the
# claim fails the round. The control runs the same rounds with claim_guard
# removed and must show more than one holder in every round, so the harness is
# shown to see a double claim. In the control every racer reaches the claim, so
# its gate opens only once all 8 have: each racer holds a flock(2) on its own
# arrival file from before it starts, and the harness takes each in turn. The
# racer's subshell alone holds it: the acquirer runs with `8>&-`, so no child
# inherits it. Inside the window (after the exists check, before the gate) the
# shim sends the racer USR1 and the racer closes it. A racer that exits first
# drops it by exiting, whatever children it left behind; no wait has a timeout.
# A gate or arrival flock the harness could not take fails the round as not
# raced. The leaked-child rows show it: the arrival file must be free the moment
# a racer that left a child running is gone, and held with the fd inherited (the
# control). The guarded run keeps a fixed start wait:
# with the guard only the winner reaches the claim, so "all 8 arrived" never holds.
echo "--- Case 7 (078): racing acquirers on one slot, exactly one holder ---"
gate7="$WORK/race/gate"
mkdir -p "$WORK/race/shim"
: > "$gate7"
cat > "$WORK/race/shim/mkdir" <<'EOF'
#!/usr/bin/env bash
[[ "$1" == -p ]] && exec "$REAL_MKDIR" "$@"
: > "$RACER"
[[ -e "$1" ]] && { echo "mkdir: cannot create directory '$1': File exists" >&2; exit 1; }
[[ -z "${ARRIVE:-}" ]] || kill -USR1 "$ARRIVE" || exit 1
perl -MFcntl=:flock -e 'open(my $f, "<", $ARGV[0]) or exit 1; flock($f, LOCK_SH) or exit 1' "$GATE7" || exit 1
"$REAL_MKDIR" "$1" 2>/dev/null || [[ -d "$1" ]]
EOF
chmod +x "$WORK/race/shim/mkdir"
REAL_MKDIR="$(command -v mkdir)"
noguard7="$WORK/race/specclaw-browser-lock-noguard"
perl -pe 's/^claim_guard\(\) \{$/claim_guard() { return 0; }\nclaim_guard_removed() {/' "$LOCK" > "$noguard7"
grep -q '^claim_guard() { return 0; }$' "$noguard7" || fail "078 guard-removed script was not built"
# reap7 <pid>: wait for a child; the shim's USR1 ends a wait early (status > 128), so wait again while it lives
reap7() { local st=129; while (( st > 128 )) && kill -0 "$1" 2>/dev/null; do wait "$1"; st=$?; done; }
# racer7 <script> <pool> <out> <claim mark> [arrive]: one acquirer, sourced in a subshell in the background.
# The racer's subshell alone holds fd 8, the arrival lock: the acquirer runs with 8>&-, and the shim's USR1
# closes it here.
racer7() {
  ( exec 7<&-
    trap 'exec 8>&-' USR1
    export SPECCLAW_BROWSER_LOCK_TIMEOUT=0 ARRIVE="${5:+$BASHPID}" RACER="$4" GATE7="$gate7" REAL_MKDIR PATH="$WORK/race/shim:$PATH"
    # shellcheck source=/dev/null
    ( . "$1" "$2" acquire > "$3" 2>/dev/null ) 8>&- &
    reap7 "$!" ) &
}
# race7 <script> <name> <holders: 1 or 2+> [arrive: open the gate once all 8 reached the claim]
race7() {
  local script="$1" name="$2" want="$3" arrive="${4:-}" bad7="" r i l7 won tried ok pids7 gate
  for (( r = 1; r <= 40; r++ )); do
    l7="$WORK/race/$name$r/.specclaw"  # a fresh pool per round: its first claim races hardest
    mkdir -p "$l7"
    printf 'verify:\n  playwright:\n    max_browsers: 1\n' > "$l7/config.yaml"
    exec 7<"$gate7"
    gate=1  # 0 when the harness could not hold the gate or take an arrival file: the round did not race
    perl -MFcntl=:flock -e 'open(my $f, "<&=", 7) or exit 1; flock($f, LOCK_EX) or exit 1' || gate=0
    pids7=()
    for (( i = 1; i <= 8; i++ )); do
      if [[ -n "$arrive" ]]; then
        exec 8>"$WORK/race/b$name$r.$i"
        perl -MFcntl=:flock -e 'open(my $f, ">&=", 8) or exit 1; flock($f, LOCK_EX) or exit 1' || gate=0
      fi
      racer7 "$script" "$l7" "$WORK/race/r$name$r.$i" "$WORK/race/a$name$r.$i" "$arrive"
      pids7+=("$!")
      [[ -z "$arrive" ]] || exec 8>&-  # the racer's copy holds the arrival lock now
    done
    if [[ -n "$arrive" ]]; then
      for (( i = 1; i <= 8; i++ )); do
        perl -MFcntl=:flock -e 'open(my $f, "<", $ARGV[0]) or exit 1; flock($f, LOCK_SH) or exit 1' "$WORK/race/b$name$r.$i" || gate=0
      done
    else
      sleep 0.3  # start gate: lets the racers reach it; a late racer only races less
    fi
    exec 7<&-
    wait "${pids7[@]}"
    won=$(cat "$WORK/race/r$name$r".* | grep -cx slot-1); won=$((won))
    tried=$(find "$WORK/race" -maxdepth 1 -name "a$name$r.*" | wc -l); tried=$((tried))
    case "$want" in
      2+) ok=$(( won >= 2 )) ;;
      *)  ok=$(( won == want )) ;;
    esac
    [[ $ok -eq 1 && $tried -eq 8 ]] || bad7="$bad7 r$r:$won/$tried"
    [[ $gate -eq 1 ]] || bad7="$bad7 r$r:no-gate"
    "$LOCK" "$l7" release slot-1 2>/dev/null || true
  done
  if [[ -z "$bad7" ]]; then
    pass "078 [$name] every round had $want holder(s) of slot-1 and 8 claim attempts (40 rounds)"
  else
    fail "078 [$name] rounds off (round:holders/attempts, want $want/8):$bad7"
  fi
}
race7 "$LOCK" guarded 1
race7 "$noguard7" claim_guard-removed 2+ arrive
# Leaked-child rows: each racer's acquirer leaves a process running past the racer's end: a child, a
# grandchild, a child left after the racer was SIGKILLed, and a child left after the racer arrived (the
# shim's USR1). Once the racers are gone, each arrival file must take a non-blocking lock at once (a state
# check, not a wait). The control is racer7 with the 8>&- taken out: the leaked process holds the lock.
leak7='sleep 600 & echo "$!" > "$RACER.leak"'
for mode in "child|$leak7" "grandchild|bash -c '$leak7'" "racer SIGKILLed|$leak7; kill -KILL \"\$ARRIVE\"" \
            "racer arrived|$leak7; mkdir \"\$RACER.dir\""; do
  printf '%s\nexit 3\n' "${mode#*|}" > "$WORK/race/leaker-${mode%%|*}"
done
eval "$(declare -f racer7 | perl -pe 's/^racer7 /racer7_inherit /; s/\) 8>&- &/) &/')"
declare -f racer7_inherit | grep -q '8>&- &' && fail "078 fd-inherited racer was not built"
for row in "racer7|0|child" "racer7|0|grandchild" "racer7|0|racer SIGKILLed" "racer7|0|racer arrived" \
           "racer7_inherit|8|child" "racer7_inherit|8|grandchild" "racer7_inherit|8|racer SIGKILLed" \
           "racer7_inherit|8|racer arrived"; do
  IFS='|' read -r fn want mode <<< "$row"
  label="leaked $mode${fn#racer7}"; label="${label/_inherit/, fd 8 inherited}"
  rm -rf "$WORK"/race/leak*.*
  pids7=()
  for (( i = 1; i <= 8; i++ )); do
    exec 8>"$WORK/race/leakb.$i"
    perl -MFcntl=:flock -e 'open(my $f, ">&=", 8) or exit 1; flock($f, LOCK_EX) or exit 1' || fail "078 [$label] arrival lock $i not taken"
    "$fn" "$WORK/race/leaker-$mode" "$WORK/race/leakpool" "$WORK/race/leakr.$i" "$WORK/race/leaka.$i" arrive
    pids7+=("$!")
    exec 8>&-
  done
  wait "${pids7[@]}"
  held=0
  for (( i = 1; i <= 8; i++ )); do
    perl -MFcntl=:flock -e 'open(my $f, "<", $ARGV[0]) or exit 2; flock($f, LOCK_SH | LOCK_NB) or exit 1' "$WORK/race/leakb.$i"
    case $? in 0) ;; 1) held=$((held + 1)) ;; *) fail "078 [$label] arrival file $i not opened" ;; esac
  done
  leaked=$(cat "$WORK"/race/leaka.*.leak 2>/dev/null | wc -l); leaked=$((leaked))
  # shellcheck disable=SC2046  # one pid per file
  kill $(cat "$WORK"/race/leaka.*.leak 2>/dev/null) 2>/dev/null
  assert_eq "078 [$label] arrival locks held after the racers exited (8 children left running)" "$want/8" "$held/$leaked"
done
echo

echo "=================================================="
echo "$PASS passed, $FAIL failed"
if [[ "$FAIL" -gt 0 ]]; then
  exit 1
fi
exit 0
