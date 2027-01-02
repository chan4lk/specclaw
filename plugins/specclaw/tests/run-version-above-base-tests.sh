#!/usr/bin/env bash
# Rows for version-above-base.sh (change 085): a change under plugins/ must bump the synced version
# strictly above the merge-base's. A throwaway repo stands in for the clone; origin/main is a local ref.
set -uo pipefail

CHECK="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/version-above-base.sh"
REPO="$(mktemp -d)"
trap 'rm -rf "$REPO"' EXIT
pass_n=0 fail_n=0
pass() { echo "PASS: $1"; pass_n=$((pass_n + 1)); }
fail() { echo "FAIL: $1"; fail_n=$((fail_n + 1)); }

g() { git -C "$REPO" -c user.name=t -c user.email=t@t "$@" >/dev/null 2>&1; }
setv() { printf '{"name": "specclaw", "version": "%s"}\n' "$1" >"$REPO/plugins/specclaw/.claude-plugin/plugin.json"; }
mkdir -p "$REPO/plugins/specclaw/.claude-plugin"
g init -q -b main && setv 1.2.3 && echo a >"$REPO/plugins/specclaw/x.sh" && echo d >"$REPO/README.md" &&
  g add -A && g commit -qm base && g update-ref refs/remotes/origin/main HEAD

# row <label> <want rc> <version> <file to touch>: a branch off main with one commit; want rc and, on a fail, both versions named.
row() {
  local label="$1" want="$2" v="$3" f="$4" out rc
  g checkout -q -B feat main && setv "$v" && echo "$label" >>"$REPO/$f" && g commit -qam "$label"
  out="$(cd "$REPO" && bash "$CHECK" 2>&1)"; rc=$?
  if [ "$rc" != "$want" ]; then fail "$label: rc $rc, want $want: $out"
  elif [ "$want" = 1 ] && ! { [[ "$out" == *"$v"* ]] && [[ "$out" == *1.2.3* ]]; }; then fail "$label: versions not named: $out"
  else pass "$label (rc $rc)"; fi
}

row "plugin changed, same version" 1 1.2.3 plugins/specclaw/x.sh
row "plugin changed, higher version" 0 1.2.4 plugins/specclaw/x.sh
row "plugin changed, lower version" 1 1.2.2 plugins/specclaw/x.sh
row "plugin changed, 1.2.10 above 1.2.3 (numeric, not text)" 0 1.2.10 plugins/specclaw/x.sh
row "docs-only change, same version" 0 1.2.3 README.md

# A version that is not dotted numbers is "not checked" (rc 2, the bad value named), never "not bumped" (round 3 B3).
for v in 1.2.4-rc1 ""; do
  g checkout -q -B feat main && setv "$v" && echo "bad $v" >>"$REPO/plugins/specclaw/x.sh" && g commit -qam "bad $v"
  out="$(cd "$REPO" && bash "$CHECK" 2>&1)"; rc=$?
  [ "$rc" = 2 ] && [[ "$out" == *"cannot parse version '$v'"* ]] && pass "malformed version '$v': not checked (rc 2)" ||
    fail "malformed version '$v': rc $rc, want 2 and \"cannot parse version '$v'\": $out"
done

# main after a merge: origin/main is HEAD, so the merge-base is HEAD and nothing differs.
row "bumped branch" 0 1.2.4 plugins/specclaw/x.sh
g checkout -q main && g merge -q --no-ff -m merge feat && g update-ref refs/remotes/origin/main HEAD
out="$(cd "$REPO" && bash "$CHECK" 2>&1)" && pass "main after a merge (merge-base is HEAD)" || fail "main after a merge: $out"

# No base ref: never a silent pass.
g update-ref -d refs/remotes/origin/main && g checkout -q -B main2 && g branch -D main
out="$(cd "$REPO" && bash "$CHECK" 2>&1)"; rc=$?
[ "$rc" = 2 ] && pass "no base ref: not checked (rc 2)" || fail "no base ref: rc $rc, want 2: $out"

echo "$pass_n passed, $fail_n failed"
[ "$fail_n" -eq 0 ]
