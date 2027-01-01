#!/usr/bin/env bash
# run-file-length-tests.sh — change 080: specclaw-file-length, the file length limit enforced by default.
# shellcheck disable=SC2016  # check() evals its single-quoted condition later, by design
set -uo pipefail

PLUGIN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_DIR="$(cd "$PLUGIN_DIR/../.." && pwd)"
BIN="$PLUGIN_DIR/bin"
FAILS=0
ok() { echo "PASS: $1"; }
ko() { echo "FAIL: $1"; FAILS=$((FAILS + 1)); }
check() { if eval "$2"; then ok "$1"; else ko "$1"; fi; }

TMP="$(mktemp -d)"
trap 'rm -rf "${TMP:?}"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null

P="$TMP/p"
BL="$P/.specclaw/gate-baseline.json"
lines() { mkdir -p "$(dirname "$P/$1")" && seq 1 "$2" | sed 's/^/x = /' > "$P/$1"; }
proj() { rm -rf "$P" && mkdir -p "$P/.specclaw" && printf '%b' "${1:-}" > "$P/.specclaw/config.yaml" && git -C "$P" init -q; }
fl() { "$BIN/specclaw-file-length" "$P" "$@" > "$TMP/o" 2> "$TMP/e"; }
rc() { fl "$@"; echo $?; }
pj() { python3 -c 'import json, sys; d = json.load(open(sys.argv[1])); print(eval(sys.argv[2]))' "$1" "$2"; }

# AC-1: over the limit fails and is named; at the limit passes; extensionless #! scripts are code.
proj; lines src/big.py 501
check "AC-1 a 501-line source file exits 1 and is named with its length" '[ "$(rc)" = 1 ] && [ "$(pj "$TMP/o" "[(v[\"rule\"], v[\"file\"], v[\"lines\"], v[\"max\"]) for v in d[\"violations\"]]")" = "[('"'file_length', 'src/big.py', 501, 500"')]" ]'
proj; lines src/ok.py 500
check "AC-1 a 500-line file exits 0" '[ "$(rc)" = 0 ]'
proj; mkdir -p "$P/bin"; { echo '#!/usr/bin/env bash'; seq 1 500; } > "$P/bin/tool"
check "AC-1 an extensionless 501-line #! script exits 1" '[ "$(rc)" = 1 ]'
proj; lines src/a.sh 500; printf 'tail' >> "$P/src/a.sh"
check "AC-1 a last line with no newline counts" '[ "$(rc)" = 1 ]'
proj; seq 1 501 | sed 's/$/\r/' > "$P/crlf.ts"
check "AC-1 CRLF line ends count one line each" '[ "$(rc)" = 1 ] && [ "$(pj "$TMP/o" "d[\"violations\"][0][\"lines\"]")" = 501 ]'

# AC-2: tests, generated, vendored, lockfiles, markdown, docs, data and pr.size_exclude are not production.
for f in tests/t.py src/a.test.ts src/FooTest.java src/generated/g.py vendor/v.go yarn.lock README.md docs/guide.txt data.json; do
  proj; lines "$f" 501
  check "AC-2 $f at 501 lines is not checked" '[ "$(rc)" = 0 ]'
done
proj 'pr:\n  size_exclude: "legacy/** other/**"\n'; lines legacy/x.py 501
check "AC-2 a pr.size_exclude path is not checked" '[ "$(rc)" = 0 ]'
proj; printf 'out/\n' > "$P/.gitignore"; lines out/x.py 501
check "AC-2 a git-ignored file is not checked" '[ "$(rc)" = 0 ]'
proj 'quality:\n  file_length_tests: true\n'; lines tests/t.py 501
check "AC-2 quality.file_length_tests: true checks test files" '[ "$(rc)" = 1 ]'

# AC-3: the limit is configurable, 0 is off, bad values and no git work tree are exit 2.
proj 'quality:\n  complexity_warn: 10\n  file_length_max: 300   # lines\n'; lines src/a.py 301
check "AC-3 file_length_max: 300 fails a 301-line file" '[ "$(rc)" = 1 ] && [ "$(pj "$TMP/o" "d[\"max\"]")" = 300 ]'
proj 'quality:\n  file_length_max: 0\n'; lines src/a.py 999
check "AC-3 file_length_max: 0 is off, visibly" '[ "$(rc)" = 0 ] && grep -q "off" "$TMP/e" && [ "$(pj "$TMP/o" "d[\"max\"]")" = 0 ]'
check "AC-3 --write-baseline with the gate off is refused" '[ "$(rc --write-baseline)" = 2 ] && [ ! -e "$BL" ]'
proj 'quality:\n  file_length_max: abc\n'; lines src/a.py 10
check "AC-3 a file_length_max that is not a whole number exits 2" '[ "$(rc)" = 2 ] && grep -q "file_length_max" "$TMP/e"'
proj; rm "$P/.specclaw/config.yaml"; lines src/a.py 501
check "AC-3 no config uses 500" '[ "$(rc)" = 1 ] && [ "$(pj "$TMP/o" "d[\"max\"]")" = 500 ]'
proj 'quality:\n  file_length_tests: maybe\n'; lines src/a.py 10
check "AC-3 file_length_tests: maybe exits 2" '[ "$(rc)" = 2 ] && grep -q "file_length_tests" "$TMP/e"'
proj; rm -rf "$P/.git"; lines src/a.py 10
check "AC-3 a directory that is not a git work tree exits 2" '[ "$(rc)" = 2 ]'

# AC-4: shrink-only through the gate baseline.
proj; lines src/big.py 600; lines src/small.py 10
check "AC-4 --write-baseline records the file and its length" '[ "$(rc --write-baseline)" = 0 ] && grep -qF "{\"tool\": \"file-length\", \"rule\": \"file_length\", \"file\": \"src/big.py\", \"symbol\": \"\", \"lines\": 600}" "$BL"'
check "AC-4 a baselined file at its recorded length passes and is listed" '[ "$(rc)" = 0 ] && [ "$(pj "$TMP/o" "len(d[\"violations\"]), [b[\"file\"] for b in d[\"baseline\"][\"baselined\"]]")" = "(0, ['"'src/big.py'"'])" ]'
lines src/big.py 601
check "AC-4 a baselined file that grows fails with its recorded length" '[ "$(rc)" = 1 ] && [ "$(pj "$TMP/o" "[(v[\"file\"], v[\"lines\"], v[\"baseline_lines\"]) for v in d[\"violations\"]]")" = "[('"'src/big.py'"', 601, 600)]" ]'
lines src/big.py 550
check "AC-4 a baselined file that shrinks but is still over passes" '[ "$(rc)" = 0 ]'
lines src/new.py 501
check "AC-4 a new file over the limit fails beside a baselined one" '[ "$(rc)" = 1 ] && [ "$(pj "$TMP/o" "[v[\"file\"] for v in d[\"violations\"]]")" = "['"'src/new.py'"']" ]'
rm "$P/src/new.py"; lines src/small.py 501
check "AC-4 a file newly crossing the limit fails" '[ "$(rc)" = 1 ]'
lines src/small.py 10; lines src/big.py 400
check "AC-4 a baselined file back under the limit is stale and passes" '[ "$(rc)" = 0 ] && [ "$(pj "$TMP/o" "[(s[\"file\"], s[\"lines\"]) for s in d[\"baseline\"][\"stale\"]]")" = "[('"'src/big.py'"', 600)]" ]'

# AC-5: a file-length entry must carry a whole number of lines; the other tools keep these entries.
entry='{"tool": "file-length", "rule": "file_length", "file": "src/big.py", "symbol": ""'
for bad in "$entry, \"count\": 1}" "$entry, \"lines\": 0}" "$entry, \"lines\": \"9\"}" "$entry, \"lines\": 9, \"count\": 1}"; do
  proj; lines src/big.py 10; printf '{"version": 1, "entries": [\n  %s\n]}\n' "$bad" > "$BL"
  "$BIN/specclaw-preset-check" "$P" > /dev/null 2>&1; pc=$?
  check "AC-5 malformed file-length entry fails closed on both tools: $bad" '[ "$(rc)" = 2 ] && grep -q "gate-baseline.json" "$TMP/e" && [ $pc = 2 ]'
done
proj; lines src/big.py 600; fl --write-baseline
"$BIN/specclaw-preset-check" "$P" --write-baseline > /dev/null 2>&1
check "AC-5 preset-check --write-baseline keeps the file-length entries" 'grep -qF "\"tool\": \"file-length\", \"rule\": \"file_length\", \"file\": \"src/big.py\", \"symbol\": \"\", \"lines\": 600}" "$BL" && grep -qF "\"tool\": \"preset-check\"" "$BL"'
check "AC-5 file-length --write-baseline keeps the preset-check entries" '[ "$(rc --write-baseline)" = 0 ] && grep -qF "\"tool\": \"preset-check\"" "$BL" && [ "$(rc)" = 0 ]'

# AC-6: new projects get the limit in their config; the size cap reads the shared path list.
"$BIN/specclaw-init" "$TMP/i" demo d > /dev/null 2>&1
check "AC-6 specclaw-init writes file_length_max: 500" 'grep -qE "^  file_length_max: 500( |$)" "$TMP/i/.specclaw/config.yaml"'
check "AC-6 the size cap's globs live only in the shared list" '! grep -q "SIZE_EXCLUDE" "$BIN/specclaw-verify" && grep -q "non-production-paths.txt" "$BIN/specclaw-verify"'

# AC-7: the guidance names the gate.
for f in skills/verify/SKILL.md references/full/verify.md skills/plan/SKILL.md references/full/plan.md skills/build/SKILL.md references/full/build.md presets/base.md; do
  check "AC-7 $f names specclaw-file-length" 'grep -q "specclaw-file-length" "$PLUGIN_DIR/$f"'
done

# AC-9: this repo holds itself to the rule.
check "AC-9 this repo passes its own file length gate" '"$BIN/specclaw-file-length" "$REPO_DIR" > "$TMP/self" 2>&1 || { cat "$TMP/self"; false; }'

echo
if [ "$FAILS" -eq 0 ]; then echo "All file length tests passed"; else echo "$FAILS file length test(s) failed"; exit 1; fi
