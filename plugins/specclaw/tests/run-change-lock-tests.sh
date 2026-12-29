#!/usr/bin/env bash
# run-change-lock-tests.sh — regression suite for bin/specclaw-change-lock, the
# per-change dispatch lock (change 038), and its wiring into specclaw-build,
# specclaw-pr, and specclaw-azdo-pr.
#
# What this pins:
#
#   AC1  a second acquire on a live lock refuses, naming the held phase/start
#   AC2  a stale lock refuses without --force, succeeds with it
#   AC3  --force on a NON-stale lock still refuses (never clears a live lock)
#   AC4  release on an absent lock exits 0 (idempotent)
#   AC5  specclaw-build setup refuses when locked; finalize releases even
#        after a recorded build failure
#   AC6  specclaw-pr / specclaw-azdo-pr refuse when locked, and release via
#        their EXIT trap on a `die` path
#   078  racing acquirers: exactly one holder per round from no lock, a
#        degenerate lock and a stale lock (--force); none from a stale lock
#        without --force and a dead-pid lock; more than one without the guard
#
# Plain bash + coreutils, plus perl for the race start gate. Run from anywhere:
#   bash plugins/specclaw/tests/run-change-lock-tests.sh
# Exits non-zero if any case fails.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="$(cd "$SCRIPT_DIR/../bin" && pwd)"

LOCK="$BIN_DIR/specclaw-change-lock"
BUILD_BIN="$BIN_DIR/specclaw-build"
PR_BIN="$BIN_DIR/specclaw-pr"
AZDO_PR_BIN="$BIN_DIR/../../specclaw-sync/bin/specclaw-azdo-pr"

for f in "$LOCK" "$BUILD_BIN" "$PR_BIN" "$AZDO_PR_BIN"; do
  if [[ ! -f "$f" ]]; then
    echo "FATAL: missing file: $f" >&2
    exit 2
  fi
done

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

PASS=0
FAIL=0
pass() { echo "PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "FAIL: $1"; FAIL=$((FAIL + 1)); }

assert_eq() {
  local label="$1" expected="$2" actual="$3"
  if [[ "$actual" == "$expected" ]]; then
    pass "$label (= '$actual')"
  else
    fail "$label — expected '$expected', got '$actual'"
  fi
}

# ─────────────────────────────────────────────────────────────────────────────
# Case 1 — acquire / status / release round-trip.
# ─────────────────────────────────────────────────────────────────────────────
echo "--- Case 1: acquire / status / release round-trip ---"
S1="$WORK/c1/.specclaw"
mkdir -p "$S1"

"$LOCK" "$S1" acquire c1 --phase build >/dev/null 2>&1
assert_eq "1a acquire on an unlocked change succeeds" "0" "$?"

st="$("$LOCK" "$S1" status c1 2>/dev/null)"
if [[ "$st" == locked\ phase=build* ]]; then
  pass "1b status reports the held phase (= '$st')"
else
  fail "1b status should report the held phase (got '$st')"
fi

"$LOCK" "$S1" release c1 >/dev/null 2>&1
assert_eq "1c release exits 0" "0" "$?"
assert_eq "1d status after release" "unlocked" "$("$LOCK" "$S1" status c1 2>/dev/null)"
echo

# ─────────────────────────────────────────────────────────────────────────────
# Case 2 (AC1) — a second acquire on a live lock refuses and names the phase
# and start time; any phase, not just the same one (the "any phase" default).
# ─────────────────────────────────────────────────────────────────────────────
echo "--- Case 2 (AC1): second acquire on a live lock refuses ---"
S2="$WORK/c2/.specclaw"
mkdir -p "$S2"
"$LOCK" "$S2" acquire c2 --phase build >/dev/null 2>&1

err2="$("$LOCK" "$S2" acquire c2 --phase verify 2>&1 >/dev/null)"
rc2=$?
if [[ "$rc2" -ne 0 ]]; then
  pass "2a second acquire (different phase) refuses (rc=$rc2)"
else
  fail "2a second acquire (different phase) should refuse (rc=$rc2)"
fi
if [[ "$err2" == *"phase=build"* && "$err2" == *"started="* ]]; then
  pass "2b refusal names the held phase and start time (= '$err2')"
else
  fail "2b refusal should name the held phase and start time (got '$err2')"
fi
"$LOCK" "$S2" release c2 >/dev/null 2>&1
echo

# ─────────────────────────────────────────────────────────────────────────────
# Case 3 (AC2, AC3) — staleness and --force.
# ─────────────────────────────────────────────────────────────────────────────
echo "--- Case 3 (AC2/AC3): stale lock refuses without --force, --force never clears a live lock ---"
S3="$WORK/c3/.specclaw"
mkdir -p "$S3/changes/c3/.lock"
cat > "$S3/changes/c3/.lock/meta.json" <<'EOF'
{"pid":1,"phase":"build","started_at":"2020-01-01T00:00:00Z","host":"old"}
EOF
mkdir -p "$S3"
printf 'git:\n  lock_stale_minutes: 120\n' > "$S3/config.yaml"

"$LOCK" "$S3" acquire c3 --phase verify >/dev/null 2>&1
assert_eq "3a stale lock without --force refuses" "1" "$?"

"$LOCK" "$S3" acquire c3 --phase verify --force >/dev/null 2>&1
assert_eq "3b stale lock WITH --force succeeds" "0" "$?"

st3="$("$LOCK" "$S3" status c3 2>/dev/null)"
if [[ "$st3" == locked\ phase=verify* ]]; then
  pass "3c the freshly-acquired lock now shows phase=verify (= '$st3')"
else
  fail "3c expected phase=verify after force-acquire (got '$st3')"
fi

# Now the lock is LIVE (just acquired) — --force must NOT clear it.
"$LOCK" "$S3" acquire c3 --phase pr --force >/dev/null 2>&1
assert_eq "3d --force on a non-stale (live) lock still refuses" "1" "$?"
st3b="$("$LOCK" "$S3" status c3 2>/dev/null)"
if [[ "$st3b" == locked\ phase=verify* ]]; then
  pass "3e the live lock survived the bogus --force (= '$st3b')"
else
  fail "3e the live lock should have survived the bogus --force (got '$st3b')"
fi
"$LOCK" "$S3" release c3 >/dev/null 2>&1
echo

# ─────────────────────────────────────────────────────────────────────────────
# Case 4 (AC4) — release is idempotent.
# ─────────────────────────────────────────────────────────────────────────────
echo "--- Case 4 (AC4): release on an absent lock is a no-op ---"
S4="$WORK/c4/.specclaw"
mkdir -p "$S4"
"$LOCK" "$S4" release never-locked >/dev/null 2>&1
assert_eq "4a release on a change with no lock exits 0" "0" "$?"
"$LOCK" "$S4" release never-locked >/dev/null 2>&1
assert_eq "4b releasing twice is still exit 0" "0" "$?"
echo

# ─────────────────────────────────────────────────────────────────────────────
# Case 5 (AC5) — specclaw-build setup refuses when locked; finalize releases
# even after a recorded build failure.
# ─────────────────────────────────────────────────────────────────────────────
echo "--- Case 5 (AC5): specclaw-build setup/finalize honour the lock ---"
GPROJ5="$WORK/build-proj"
mkdir -p "$GPROJ5"
(
  cd "$GPROJ5"
  git init -q .
  git config user.email t@t && git config user.name t
  git commit -q --allow-empty -m init
  mkdir -p .specclaw/changes/c5
  printf 'git:\n  strategy: "branch-per-change"\n  branch_prefix: "specclaw/"\n' > .specclaw/config.yaml
  printf '# t\n- [x] `T1` — x\n' > .specclaw/changes/c5/tasks.md
)

# Pre-lock the change from an "other dispatch".
(cd "$GPROJ5" && bash "$LOCK" .specclaw acquire c5 --phase verify >/dev/null 2>&1)
setup_err="$(cd "$GPROJ5" && bash "$BUILD_BIN" setup .specclaw c5 2>&1 >/dev/null)"
setup_rc=$?
if [[ "$setup_rc" -ne 0 ]]; then
  pass "5a setup refuses when the change is already locked (rc=$setup_rc)"
else
  fail "5a setup should refuse when the change is already locked (rc=$setup_rc)"
fi
if [[ "$setup_err" == *"change-lock"* ]]; then
  pass "5b setup's refusal names the lock error"
else
  fail "5b setup's refusal should name the lock error (got '$setup_err')"
fi
(cd "$GPROJ5" && bash "$LOCK" .specclaw release c5 >/dev/null 2>&1)

# Now a real setup should succeed and hold the lock.
(cd "$GPROJ5" && bash "$BUILD_BIN" setup .specclaw c5 >/dev/null 2>&1)
st5="$(cd "$GPROJ5" && bash "$LOCK" .specclaw status c5 2>/dev/null)"
if [[ "$st5" == locked\ phase=build* ]]; then
  pass "5c setup acquired the lock (= '$st5')"
else
  fail "5c setup should have acquired the lock (got '$st5')"
fi

# finalize (no test/lint/build configured, so it can only report build_status
# from the task counts; a failed task count still must release the lock).
printf '# t\n- [!] `T1` — x\n' > "$GPROJ5/.specclaw/changes/c5/tasks.md"
(cd "$GPROJ5" && bash "$BUILD_BIN" finalize .specclaw c5 >/dev/null 2>&1)
st5b="$(cd "$GPROJ5" && bash "$LOCK" .specclaw status c5 2>/dev/null)"
assert_eq "5d finalize releases the lock even after a failed task count" "unlocked" "$st5b"
echo

# ─────────────────────────────────────────────────────────────────────────────
# Case 6 (AC6) — specclaw-pr / specclaw-azdo-pr refuse when locked, and
# release via their EXIT trap on a `die` path.
# ─────────────────────────────────────────────────────────────────────────────
echo "--- Case 6 (AC6): specclaw-pr / specclaw-azdo-pr honour the lock and release via trap ---"
for pair in "specclaw-pr:$PR_BIN" "specclaw-azdo-pr:$AZDO_PR_BIN"; do
  name="${pair%%:*}"; bin="${pair#*:}"
  GPROJ6="$WORK/${name}-proj"
  mkdir -p "$GPROJ6"
  (
    cd "$GPROJ6"
    git init -q .
    git config user.email t@t && git config user.name t
    git commit -q --allow-empty -m init
    mkdir -p .specclaw/changes/c6
    printf 'git:\n  strategy: "branch-per-change"\n' > .specclaw/config.yaml
  )

  # Pre-lock it — the script must refuse before ever reaching validate_phase.
  (cd "$GPROJ6" && bash "$LOCK" .specclaw acquire c6 --phase build >/dev/null 2>&1)
  out="$(cd "$GPROJ6" && bash "$bin" .specclaw c6 2>&1)"
  rc=$?
  if [[ "$rc" -ne 0 ]]; then
    pass "6a $name refuses when the change is locked (rc=$rc)"
  else
    fail "6a $name should refuse when the change is locked (rc=$rc)"
  fi
  if [[ "$out" == *"change-lock"* ]]; then
    pass "6b $name's refusal names the lock error"
  else
    fail "6b $name's refusal should name the lock error (got '$out')"
  fi
  # The pre-existing (other dispatch's) lock must survive untouched — this
  # script never acquired it, so it must not release it either.
  st6="$(cd "$GPROJ6" && bash "$LOCK" .specclaw status c6 2>/dev/null)"
  if [[ "$st6" == locked\ phase=build* ]]; then
    pass "6c $name did not release a lock it never held"
  else
    fail "6c $name should not have touched the pre-existing lock (got '$st6')"
  fi
  (cd "$GPROJ6" && bash "$LOCK" .specclaw release c6 >/dev/null 2>&1)

  # Now let the script acquire its own lock, then hit a later `die` (missing
  # verify-report.md is an early, reliable failure point in both scripts) —
  # the EXIT trap must still release it.
  out2="$(cd "$GPROJ6" && bash "$bin" .specclaw c6 2>&1)"
  rc2=$?
  if [[ "$rc2" -ne 0 ]]; then
    pass "6d $name exits non-zero on a real validation failure (rc=$rc2, out='$out2')"
  else
    fail "6d $name should have failed validation (no spec/tasks/verify-report present)"
  fi
  st6b="$(cd "$GPROJ6" && bash "$LOCK" .specclaw status c6 2>/dev/null)"
  assert_eq "6e $name's EXIT trap released the lock after a die" "unlocked" "$st6b"
done
echo

# ─────────────────────────────────────────────────────────────────────────────
# Case 7 (078) — racing acquirers, 8 per round, 10 rounds per row. A row is a
# starting state of the lock, the acquire flags, the script, and how many must
# end holding it: none, degenerate (`.lock` without `meta.json`) and stale with
# --force reach different clear-then-claim paths and must end with exactly one
# holder. A stale lock without --force and a lock with a dead pid but a fresh
# timestamp (pid is diagnostic only) must end with none. The last three rows run
# none, degenerate and stale --force with claim_guard removed and must end with
# more than one in every round: the controls, which show the harness sees a
# double claim on each clear-then-claim path. In a control every racer reaches
# the claim, so the gate opens only once all 8 have: each racer holds a flock(2)
# on its own arrival file from before it starts, and the harness takes each file
# in turn. The racer's subshell alone holds it: every command the racer runs gets
# `8>&-`, so no child inherits it. Inside the window (after the exists check,
# before the gate) the shim sends the racer USR1 and the racer closes it. A racer
# that exits first (it died, or it was refused) drops it by exiting, whatever
# children it left behind; no wait has a timeout. A gate or arrival flock the
# harness could not take fails the round as not raced. The leaked-child rows show
# it: a racer that leaves a child running past its exit, and the arrival file must
# be free the moment the racer is gone; with the fd inherited (the control) it is
# held.
# The racers run with a `mkdir` shim that behaves as uutils coreutils 0.10.0
# does (exists check, then mkdir(2), EEXIST on a directory counts as success),
# with the flock(2) start gate between the check and mkdir(2). Every racer that
# reaches the claim before the gate opens is then inside that window together.
# The shim marks each racer that attempts a claim, and every round must show 8:
# a racer that never reached the claim fails the round. The guarded rows open
# the gate after a fixed start wait, not on arrivals: with the guard only the
# winner reaches the claim while the rest wait on the guard, so "all 8 arrived"
# never holds there. An atomic mkdir would not save an unguarded lock either:
# `meta.json` is written after `mkdir .lock`, and a racer that sees `.lock`
# without it clears it as degenerate and claims it.
# ─────────────────────────────────────────────────────────────────────────────
echo "--- Case 7: racing acquirers ---"
S7="$WORK/c7/.specclaw"
mkdir -p "$S7/changes/c7" "$WORK/c7/shim"
GATE7="$WORK/c7/gate"
: > "$GATE7"
cat > "$WORK/c7/shim/mkdir" <<'EOF'
#!/usr/bin/env bash
[[ "$1" == -p ]] && exec "$REAL_MKDIR" "$@"
: > "$RACER"
[[ -e "$1" ]] && { echo "mkdir: cannot create directory '$1': File exists" >&2; exit 1; }
[[ -z "${ARRIVE:-}" ]] || kill -USR1 "$ARRIVE" || exit 1
perl -MFcntl=:flock -e 'open(my $f, "<", $ARGV[0]) or exit 1; flock($f, LOCK_SH) or exit 1' "$GATE7" || exit 1
"$REAL_MKDIR" "$1" 2>/dev/null || [[ -d "$1" ]]
EOF
chmod +x "$WORK/c7/shim/mkdir"
# reap7 <pid>: wait for a child; the shim's USR1 ends a wait early (status > 128), so wait again while it lives
reap7() { local st=129; while (( st > 128 )) && kill -0 "$1" 2>/dev/null; do wait "$1"; st=$?; done; }
# racer7 <i> <script> <flags> [arrive]: one acquirer in the background. Its subshell alone holds fd 8,
# the arrival lock: the acquirer runs with 8>&-, and the shim's USR1 closes it here.
racer7() {
  ( exec 7<&-
    trap 'exec 8>&-' USR1
    me=$BASHPID
    # shellcheck disable=SC2086  # $3 is empty or one flag
    { ARRIVE="${4:+$me}" RACER="$WORK/c7/a.$1" GATE7="$GATE7" REAL_MKDIR="$REAL_MKDIR" PATH="$WORK/c7/shim:$PATH" \
        "$2" "$S7" acquire c7 --phase build $3 >/dev/null 2>&1
      echo "$?" > "$WORK/c7/r.$1"; } 8>&- &
    reap7 "$!" ) &
}
REAL_MKDIR="$(command -v mkdir)"
NOGUARD="$WORK/c7/specclaw-change-lock-noguard"
perl -pe 's/^claim_guard\(\) \{$/claim_guard() { return 0; }\nclaim_guard_removed() {/' "$LOCK" > "$NOGUARD"
chmod +x "$NOGUARD"
grep -q '^claim_guard() { return 0; }$' "$NOGUARD" || fail "7 guard-removed script was not built"
L7="$S7/changes/c7/.lock"
true & dead7=$!; wait "$dead7"
# row: <state>|<acquire flags>|<script>|<holders: 0, 1 or 2+>
for row in "none||$LOCK|1" "degenerate||$LOCK|1" "stale|--force|$LOCK|1" \
           "stale||$LOCK|0" "dead-pid||$LOCK|0" \
           "none||$NOGUARD|2+" "degenerate||$NOGUARD|2+" "stale|--force|$NOGUARD|2+"; do
  IFS='|' read -r state flags script want <<< "$row"
  label="$state${flags:+ $flags}"
  [[ "$script" == "$NOGUARD" ]] && label="$label, claim_guard removed"
  bad7=""
  for (( r = 1; r <= 10; r++ )); do
    rm -rf "$L7" "$WORK"/c7/r* "$WORK"/c7/a* "$WORK"/c7/b.*
    case "$state" in
      degenerate) mkdir "$L7" ;;
      stale) mkdir "$L7"
             echo '{"pid":1,"phase":"build","started_at":"2020-01-01T00:00:00Z","host":"old"}' > "$L7/meta.json" ;;
      dead-pid) mkdir "$L7"
                echo "{\"pid\":$dead7,\"phase\":\"build\",\"started_at\":\"$(date -u +%Y-%m-%dT%H:%M:%SZ)\",\"host\":\"$(hostname)\"}" > "$L7/meta.json" ;;
    esac
    exec 7<"$GATE7"
    gate=1  # 0 when the harness could not hold the gate or take an arrival file: the round did not race
    perl -MFcntl=:flock -e 'open(my $f, "<&=", 7) or exit 1; flock($f, LOCK_EX) or exit 1' || gate=0
    pids7=()
    arrive=""; [[ "$script" == "$NOGUARD" ]] && arrive=1
    for (( i = 1; i <= 8; i++ )); do
      if [[ -n "$arrive" ]]; then
        exec 8>"$WORK/c7/b.$i"
        perl -MFcntl=:flock -e 'open(my $f, ">&=", 8) or exit 1; flock($f, LOCK_EX) or exit 1' || gate=0
      fi
      racer7 "$i" "$script" "$flags" "$arrive"
      pids7+=("$!")
      [[ -z "$arrive" ]] || exec 8>&-  # the racer's copy holds the arrival lock now
    done
    if [[ -n "$arrive" ]]; then
      for (( i = 1; i <= 8; i++ )); do
        perl -MFcntl=:flock -e 'open(my $f, "<", $ARGV[0]) or exit 1; flock($f, LOCK_SH) or exit 1' "$WORK/c7/b.$i" || gate=0
      done
    else
      sleep 0.3  # start gate: lets the racers reach it; a late racer only races less
    fi
    exec 7<&-
    wait "${pids7[@]}"
    won=$(grep -lx 0 "$WORK"/c7/r.* | wc -l); won=$((won))
    tried=$(find "$WORK/c7" -maxdepth 1 -name 'a.*' | wc -l); tried=$((tried))
    case "$want" in
      2+) ok=$(( won >= 2 )) ;;
      *)  ok=$(( won == want )) ;;
    esac
    [[ $ok -eq 1 && $tried -eq 8 ]] || bad7="$bad7 r$r:$won/$tried"
    [[ $gate -eq 1 ]] || bad7="$bad7 r$r:no-gate"
  done
  if [[ -z "$bad7" ]]; then
    pass "7 [$label] every round: $want holder(s), 8 claim attempts (10 rounds)"
  else
    fail "7 [$label] rounds off (round:holders/attempts, want $want/8):$bad7"
  fi
done
rm -rf "$L7"
# Leaked-child rows: each racer's acquirer leaves a process running past the racer's end: a child, a
# grandchild, a child left after the racer was SIGKILLed, and a child left after the racer arrived (the
# shim's USR1). Once the racers are gone, each arrival file must take a non-blocking lock at once (a state
# check, not a wait). The control is racer7 with the 8>&- taken out: the leaked process holds the lock.
leak7='sleep 600 & echo "$!" > "$RACER.leak"'
for mode in "child|$leak7" "grandchild|bash -c '$leak7'" "racer SIGKILLed|$leak7; kill -KILL \"\$ARRIVE\"" \
            "racer arrived|$leak7; mkdir \"\$RACER.dir\""; do
  printf '#!/usr/bin/env bash\n%s\nexit 3\n' "${mode#*|}" > "$WORK/c7/leaker-${mode%%|*}"
  chmod +x "$WORK/c7/leaker-${mode%%|*}"
done
eval "$(declare -f racer7 | perl -pe 's/^racer7 /racer7_inherit /; s/\} 8>&- &/} &/')"
declare -f racer7_inherit | grep -q '8>&- &' && fail "7 fd-inherited racer was not built"
for row in "racer7|0|child" "racer7|0|grandchild" "racer7|0|racer SIGKILLed" "racer7|0|racer arrived" \
           "racer7_inherit|8|child" "racer7_inherit|8|grandchild" "racer7_inherit|8|racer SIGKILLed" \
           "racer7_inherit|8|racer arrived"; do
  IFS='|' read -r fn want mode <<< "$row"
  label="leaked $mode${fn#racer7}"; label="${label/_inherit/, fd 8 inherited}"
  rm -rf "$WORK"/c7/a* "$WORK"/c7/b.* "$WORK"/c7/r.*
  pids7=()
  for (( i = 1; i <= 8; i++ )); do
    exec 8>"$WORK/c7/b.$i"
    perl -MFcntl=:flock -e 'open(my $f, ">&=", 8) or exit 1; flock($f, LOCK_EX) or exit 1' || fail "7 [$label] arrival lock $i not taken"
    "$fn" "$i" "$WORK/c7/leaker-$mode" "" 1
    pids7+=("$!")
    exec 8>&-
  done
  wait "${pids7[@]}"
  held=0
  for (( i = 1; i <= 8; i++ )); do
    perl -MFcntl=:flock -e 'open(my $f, "<", $ARGV[0]) or exit 2; flock($f, LOCK_SH | LOCK_NB) or exit 1' "$WORK/c7/b.$i"
    case $? in 0) ;; 1) held=$((held + 1)) ;; *) fail "7 [$label] arrival file $i not opened" ;; esac
  done
  leaked=$(cat "$WORK"/c7/a.*.leak 2>/dev/null | wc -l); leaked=$((leaked))
  # shellcheck disable=SC2046  # one pid per file
  kill $(cat "$WORK"/c7/a.*.leak 2>/dev/null) 2>/dev/null
  assert_eq "7 [$label] arrival locks held after the racers exited (8 children left running)" "$want/8" "$held/$leaked"
done
rm -rf "$WORK"/c7/a* "$WORK"/c7/b.* "$WORK"/c7/r.*
echo

# ─────────────────────────────────────────────────────────────────────────────
# Summary
# ─────────────────────────────────────────────────────────────────────────────
echo "=================================================="
echo "$PASS passed, $FAIL failed"
if [[ "$FAIL" -gt 0 ]]; then
  exit 1
fi
exit 0
