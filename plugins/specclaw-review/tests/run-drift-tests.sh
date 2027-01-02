#!/usr/bin/env bash
# run-drift-tests.sh — verdict after commits that follow the final pass (change 084), and the base branch
# that the drift check and every review diff start from (change 085).
#
# A merge of the base branch is exempt only when the branch's own diff is unchanged (records and
# manifest version lines aside); everything else is drift. Offline: the backend is `cat <file>`.
# shellcheck disable=SC2016  # check() evals its single-quoted condition later
set -uo pipefail

PLUGIN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SR="$PLUGIN_DIR/bin/specclaw-review"
FAILS=0
ok() { echo "PASS: $1"; }
ko() { echo "FAIL: $1"; FAILS=$((FAILS + 1)); }
check() { if eval "$2"; then ok "$1"; else ko "$1"; fi; }

TMP="$(mktemp -d)"
if [ -n "${KEEP:-}" ]; then echo "TMP=$TMP"; else trap 'rm -rf "$TMP"' EXIT; fi
export PYTHONDONTWRITEBYTECODE=1 GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

CH=084-x
manifest() {  # <file> <version> [description]: a plugin manifest with one version line
  mkdir -p "$(dirname "$1")" && printf '{\n  "name": "p",\n  "version": "%s",\n  "description": "%s"\n}\n' "$2" "${3:-d}" > "$1"
}
bump() { manifest .claude-plugin/marketplace.json "$@"; manifest plugins/p/.claude-plugin/plugin.json "$@"; }

# main: a.py (the branch edits its line 2), m.py (only main edits it), manifests at 0.1.0.
# feat: edits a.py and bumps to 0.2.0 (description $2, default d), then a clean final pass, records committed.
# Leaves cwd in the repo.
mkrepo() {
  local d="$TMP/$1"
  mkdir -p "$d/.specclaw/changes/$CH" && cd "$d" || exit 1
  git init -q -b main && git config core.autocrlf false
  printf 'def f(a):\n    return a\n\n\n# end\n' > a.py
  printf 'x = 1\n' > m.py
  bump 0.1.0
  printf 'presets: []\ngit:\n  base_branch: main\nreview:\n  backend: "cat %s.out.json"\n' "$d" > .specclaw/config.yaml
  echo '[]' > "$d.out.json"
  git add -A && git commit -qm init && git checkout -qb feat
  sed -i 's/return a$/return a + 1/' a.py
  bump 0.2.0 "${2:-d}"
  git commit -qam change
  "$SR" run --change "$CH" --final >/dev/null || ko "$1: final pass did not run clean"
  git add -A && git commit -qm records
}
on_main() { git checkout -q main && eval "$1" && git commit -qam "main: $2" && git checkout -q feat; }
verdict() { "$SR" verdict --change "$CH" >/dev/null 2>&1; echo $?; }

# AC-1: a pure base merge keeps the verdict; --head at the merge too.
mkrepo pure
on_main 'printf "x = 2\n" > m.py' m
git merge -q --no-edit main
check "084 AC-1 a pure base merge after the final pass: verdict exit 0" '[ "$(verdict)" = 0 ]'
check "084 AC-1 a pure base merge: verdict --head at the merge exits 0" '"$SR" verdict --change "$CH" --head "$(git rev-parse HEAD)" >/dev/null 2>&1'
"$SR" verdict --change "$CH" > "$TMP/pure.out" 2>&1
check "084 AC-1 the verdict line names the base merge" 'grep -q "base merge, branch diff unchanged" "$TMP/pure.out"'

# AC-2: a conflict resolution that edits the branch's own file is drift.
mkrepo conflict
on_main 'printf "def f(a):\n    return a - 1\n" > a.py' a
git merge -q --no-edit main >/dev/null 2>&1
printf 'def f(a):\n    return a + 100\n' > a.py
git add -A && git commit -q --no-edit
check "084 AC-2 a base merge whose resolution edits a branch file: verdict exit 1" '[ "$(verdict)" = 1 ]'

# AC-2: a hand edit in an otherwise clean base merge is drift.
mkrepo handedit
on_main 'printf "x = 2\n" > m.py' m
git merge -q --no-commit main && printf 'y = 0\n' > hand.py && git add -A && git commit -q --no-edit
check "084 AC-2 a hand edit inside a base merge: verdict exit 1" '[ "$(verdict)" = 1 ]'

# AC-2: a base edit to another hunk of a branch file merges cleanly but moves the pre-image: drift (byte-identical rule).
mkrepo hunk
on_main 'sed -i "s/# end/# the end/" a.py' a-tail
git merge -q --no-edit main
check "084 AC-2 a clean base merge that edits another hunk of a branch file: verdict exit 1" '[ "$(verdict)" = 1 ] && grep -q "return a + 1" a.py && grep -q "# the end" a.py'

# AC-3: a merge whose second parent is not on the base branch is drift, even when it only adds records.
mkrepo nonbase
on_main 'printf "x = 2\n" > m.py' m
git checkout -q -b other main && echo r > .specclaw/r.md && git add -A && git commit -qm records-on-other && git checkout -q feat
git merge -q --no-edit other
check "084 AC-3 a merge of a non-base branch (base plus a records commit): verdict exit 1" '[ "$(verdict)" = 1 ]'
mkrepo nonbase2
git checkout -q -b side main && printf 'z = 1\n' > o.py && git add -A && git commit -qm side && git checkout -q feat
git merge -q --no-edit side
check "084 AC-3 a merge of a non-base branch with code: verdict exit 1" '[ "$(verdict)" = 1 ]'

# AC-4: a normal code commit after the final pass is drift, with or without a base merge.
mkrepo code
printf 'def f(a):\n    return a + 2\n' > a.py && git commit -qam code
check "084 AC-4 a code commit after the final pass: verdict exit 1" '[ "$(verdict)" = 1 ]'
on_main 'printf "x = 2\n" > m.py' m
git merge -q --no-edit main
check "084 AC-4 a code commit, then a pure base merge: verdict exit 1" '[ "$(verdict)" = 1 ]'

# AC-5: version lines of the manifests may change in the merge; any other manifest line may not.
mkrepo version
on_main 'bump 0.1.1' version
git merge -q --no-edit main >/dev/null 2>&1
bump 0.2.1 && git add -A && git commit -q --no-edit
check "084 AC-5 a base merge that re-bumps only the manifest versions: verdict exit 0" '[ "$(verdict)" = 0 ]'
mkrepo manifest
on_main 'bump 0.1.1' version
git merge -q --no-edit main >/dev/null 2>&1
bump 0.2.1 changed && git add -A && git commit -q --no-edit
check "084 AC-5 a base merge that also changes a manifest description: verdict exit 1" '[ "$(verdict)" = 1 ]'
mkrepo ownmanifest changed
on_main 'bump 0.1.1' version
git merge -q --no-edit main >/dev/null 2>&1
bump 0.2.1 changed && git add -A && git commit -q --no-edit
check "084 AC-5 the branch changed a manifest beyond its version; a base merge re-bumps only the version: verdict exit 0" '[ "$(verdict)" = 0 ]'

# AC-6: a git failure during the check is drift, never an exemption and never a crash.
mkrepo gitfail
on_main 'printf "x = 2\n" > m.py' m
git merge -q --no-edit main
git branch -q -m main gone
check "084 AC-6 the base branch cannot be resolved during the check: verdict exit 1" '[ "$(verdict)" = 1 ]'
git branch -q -m gone main
check "084 AC-6 a git error inside the check is drift with its reason" 'python3 - "$PLUGIN_DIR/lib" <<"PY"
import sys; sys.path.insert(0, sys.argv[1]); import review_core as rc, review_drift as rd
cfg = rc.Config(rc.find_root())
real = rc.git
def git(root, *args, **kw):
    if args[:2] == ("merge-base", "--all"):
        raise rc.ReviewError("git merge-base: fatal: simulated")
    return real(root, *args, **kw)
rc.git = git
fsha = rc.git(cfg.root, "rev-parse", "HEAD^1^1").strip()
ok, note = rd.final_pass_drift(cfg, fsha)
assert not ok and "simulated" in note, (ok, note)
PY'

# 085: the base branch keeps every segment but one leading refs/remotes/origin/, origin/ or refs/heads/.
# The fixture table also drives base_config_branch (run-size-cap-tests.sh) and baseBranchFrom (base.spec.ts).
check "085 AC-4 base_branch parity: every fixture row through parse_block + review_drift.branch_name" 'python3 - "$PLUGIN_DIR/lib" "$PLUGIN_DIR/../specclaw/tests/fixtures/base-branch.tsv" <<"PY"
import sys; sys.path.insert(0, sys.argv[1]); import review_core as rc, review_drift as rd
bad = []
for row in open(sys.argv[2], encoding="utf-8").read().strip().split("\n"):
    name, config, want = row.split("|")
    got = rd.branch_name(rc.parse_block(config.replace("\\r", "\r").replace("\\n", "\n"), "git").get("base_branch") or "")
    if got != ("" if want == "-" else want):
        bad.append((name, got, want))
assert not bad, bad
PY'

# <dir> <git.base_branch> <origin/HEAD branch, or -> <branch>...: a clone whose origin holds main and each branch,
# all at one commit (LOCAL=1: local branches of those names too); prints base_ref, or ERR and the reason.
base_of() {
  local d="$TMP/$1" cfg="$2" head="$3" b; shift 3
  git init -q --bare -b main "$d.git" && git init -q -b main "$d" && cd "$d" || exit 1
  mkdir -p .specclaw && echo '[]' > "$d.out.json"
  printf 'presets: []\ngit:\n  base_branch: %s\nreview:\n  backend: "cat %s.out.json"\n' "$cfg" "$d" > .specclaw/config.yaml
  git add -A && git commit -qm init && git remote add origin "$d.git"
  for b in main "$@"; do git push -q origin "main:refs/heads/$b"; done
  [ -z "${LOCAL:-}" ] || for b in "$@"; do git branch -q "$b"; done
  git fetch -q origin
  [ "$head" = - ] || git symbolic-ref refs/remotes/origin/HEAD "refs/remotes/origin/$head"
  python3 - "$PLUGIN_DIR/lib" <<"PY"
import sys; sys.path.insert(0, sys.argv[1]); import review_core as rc
try:
    print(rc.base_ref(rc.Config(rc.find_root())))
except rc.ReviewError as e:
    print("ERR", e)
PY
}
BATCH=batch/2026-12-30-all
got="$(base_of headbatch "" "$BATCH" "$BATCH")"
check "085 AC-1 no git.base_branch, origin/HEAD -> origin/$BATCH: base_ref keeps batch/ (got '$got')" '[ "$got" = "origin/$BATCH" ]'
cd "$TMP/headbatch" && git checkout -q -b feat && printf 'x = 1\n' > a.py && mkdir -p .specclaw/changes/085-x && git add -A && git commit -qm change
check "085 AC-1 specclaw-review run diffs against origin/$BATCH (exit 0)" '"$SR" run --change 085-x >/dev/null 2>&1'
got="$(base_of headnested "" feature/x/y feature/x/y)"
check "085 AC-1 origin/HEAD -> origin/feature/x/y: base_ref keeps every segment (got '$got')" '[ "$got" = origin/feature/x/y ]'
got="$(base_of headtail "" release/main release/main)"
check "085 AC-2 origin/HEAD -> origin/release/main with origin/main present: base_ref is not origin/main (got '$got')" '[ "$got" = origin/release/main ]'
n=0
for cfg in "$BATCH" "origin/$BATCH" "refs/heads/$BATCH" "refs/remotes/origin/$BATCH"; do
  n=$((n + 1)); got="$(base_of "cfg$n" "$cfg" - "$BATCH")"
  check "085 AC-3 git.base_branch $cfg: base_ref origin/$BATCH (got '$got')" '[ "$got" = "origin/$BATCH" ]'
done
got="$(LOCAL=1 base_of localtoo "refs/heads/$BATCH" - "$BATCH")"
check "085 AC-3 git.base_branch refs/heads/$BATCH with a local $BATCH too: origin/ wins (got '$got')" '[ "$got" = "origin/$BATCH" ]'

cd "$TMP" || exit 1
echo
[ "$FAILS" -eq 0 ] && echo "All drift tests passed." || echo "$FAILS failure(s)."
exit $((FAILS > 0))
