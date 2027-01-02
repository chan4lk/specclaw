#!/usr/bin/env bash
# Rows for version-above-base.sh (change 085): a change under plugins/ must bump the synced version
# strictly above the merge-base's. A throwaway repo stands in for the clone; origin/main is a local ref.
set -uo pipefail
unset BASE_REF   # CI sets it for the check; each row sets its own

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

# A PR into batch/x (CI's BASE_REF): compared with origin/batch/x, which is at 1.2.5 while main is at 1.2.3.
g checkout -q -B batch/x main && setv 1.2.5 && echo b >>"$REPO/plugins/specclaw/x.sh" && g commit -qam batch &&
  g update-ref refs/remotes/origin/batch/x HEAD && g checkout -q -B feat batch/x && echo f >>"$REPO/plugins/specclaw/x.sh" && g commit -qam f
# brow <label> <want rc> <needle> [env...]: the check on feat (1.2.5, off batch/x) with the env given.
brow() {
  local label="$1" want="$2" needle="$3" out rc; shift 3
  out="$(cd "$REPO" && env "$@" bash "$CHECK" 2>&1)"; rc=$?
  [ "$rc" = "$want" ] && [[ "$out" == *"$needle"* ]] && pass "$label (rc $rc)" || fail "$label: rc $rc, want $want and '$needle': $out"
}
brow "BASE_REF=batch/x: 1.2.5 is not above origin/batch/x's 1.2.5" 1 "not above 1.2.5 at the merge-base with origin/batch/x" BASE_REF=batch/x
brow "BASE_REF set, origin/\$BASE_REF missing: not checked, no fall back to main" 2 "base ref origin/nope not found" BASE_REF=nope
brow "BASE_REF unset, no config, no origin/HEAD: origin/main's 1.2.3" 0 "1.2.5 is above 1.2.3 at the merge-base with origin/main"
g symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/batch/x
brow "BASE_REF unset: origin/HEAD (origin/batch/x) before main" 1 "at the merge-base with origin/batch/x"
g symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main && mkdir -p "$REPO/.specclaw" && printf 'git:\n  base_branch: batch/x\n' >"$REPO/.specclaw/config.yaml"
brow "BASE_REF unset: git.base_branch (batch/x) before origin/HEAD (main)" 1 "at the merge-base with origin/batch/x"
rm -rf "$REPO/.specclaw" && g symbolic-ref -d refs/remotes/origin/HEAD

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
