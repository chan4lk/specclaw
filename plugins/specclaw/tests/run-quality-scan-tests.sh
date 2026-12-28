#!/usr/bin/env bash
# run-quality-scan-tests.sh — change 042, Stage 4: one case per acceptance criterion (AC-12).
# jscpd and lizard are faked on PATH so the suite needs no network; the fakes emit
# the real tools' report shapes (jscpd v5 JSON, lizard --csv).
# shellcheck disable=SC2016,SC2329  # check() evals its single-quoted condition later, by design
set -uo pipefail

PLUGIN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCAN="$PLUGIN_DIR/bin/specclaw-quality-scan"
FAILS=0
ok() { echo "PASS: $1"; }
ko() { echo "FAIL: $1"; FAILS=$((FAILS + 1)); }
check() { if eval "$2"; then ok "$1"; else ko "$1"; fi; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
FAKE="$TMP/fake"; mkdir -p "$FAKE" "$TMP/p/src"
for t in jq git mktemp; do ln -s "$(command -v "$t")" "$FAKE/$t"; done; ln -s "$BASH" "$FAKE/bash"
cat > "$FAKE/jscpd" <<'JS'
#!/usr/bin/env bash
out=""; while [ $# -gt 0 ]; do [ "$1" = --output ] && out="$2"; shift; done
mkdir -p "$out"
cat > "$out/jscpd-report.json" <<'J'
{"duplicates":[{"lines":20,"fragment":"x","firstFile":{"name":"src/a.ts","start":1,"end":20},"secondFile":{"name":"src/b.ts","start":3,"end":22}}],
 "summary":{"by":"lines","files":[{"path":"src/a.ts","lines":22},{"path":"src/b.ts","lines":22}]}}
J
JS
cat > "$FAKE/lizard" <<'LZ'
#!/usr/bin/env bash
echo 'NLOC,CCN,token,PARAM,length,location,file,function,long_name,start,end'
echo '20,2,90,1,20,"alpha@1-20@./src/a.ts","./src/a.ts","alpha","alpha( x )",1,20'
LZ
chmod +x "$FAKE/jscpd" "$FAKE/lizard"
(cd "$TMP/p" && git init -q && printf 'export const a = 1\n' > src/a.ts && cp src/a.ts src/b.ts)
run() { (cd "$TMP/p" && PATH="$1:/usr/bin:/bin" "$SCAN" . "${@:2}"); }

# AC-12: a planted 20-line duplicate is listed with both locations; --gate exits 1 above duplication_high.
out="$(run "$FAKE")"
check "AC-12 duplicate listed with both locations" '[ "$(jq -c ".duplicates[0] | [.lines, .a.file, .a.start, .b.file, .b.start]" <<<"$out")" = "[20,\"src/a.ts\",1,\"src/b.ts\",3]" ]'
run "$FAKE" --gate >/dev/null; rc=$?
check "AC-12 --gate exits 1 above the high threshold" '[ "$rc" = 1 ]'

# Change 046: zero clones must still measure every scanned file. An empty duplicated list used to
# defeat the NR == FNR join, leaving jscpd at parse_error and the gate at not_run.
mkdir -p "$TMP/fake0" "$TMP/p0/src"
for t in jq git mktemp; do ln -s "$(command -v "$t")" "$TMP/fake0/$t"; done; ln -s "$BASH" "$TMP/fake0/bash"
cp "$FAKE/lizard" "$TMP/fake0/lizard"
cat > "$TMP/fake0/jscpd" <<'JS'
#!/usr/bin/env bash
out=""; while [ $# -gt 0 ]; do [ "$1" = --output ] && out="$2"; shift; done
mkdir -p "$out"
cat > "$out/jscpd-report.json" <<'J'
{"duplicates":[],"summary":{"by":"lines","files":[{"path":"src/a.ts","lines":1},{"path":"src/b.ts","lines":1}]}}
J
JS
chmod +x "$TMP/fake0/jscpd" "$TMP/fake0/lizard"
(cd "$TMP/p0" && git init -q && printf 'export const a = 1\n' > src/a.ts && printf 'export const b = 2\n' > src/b.ts)
out="$(cd "$TMP/p0" && PATH="$TMP/fake0:/usr/bin:/bin" "$SCAN" . --gate)"; rc=$?
check "046 zero clones → jscpd ran, 0 duplicated lines, gate pass" '[ "$rc" = 0 ] && [ "$(jq -r .tools.jscpd <<<"$out")" = ran ] && [ "$(jq -r .totals.duplicated_lines <<<"$out")" = 0 ] && [ "$(jq -r .gate <<<"$out")" = pass ]'

# 2 MiB is above macOS ARG_MAX (1 MiB), Linux default ARG_MAX (2 MiB) and Linux MAX_ARG_STRLEN (128 KiB), whatever this host reports.
# Change 068 AC-1: each table larger than the OS argument limit must reach jq by file.
# BIG names the table the fakes inflate: funcs (lizard rows), dup (jscpd summary rows), clones (jscpd pairs).
mkdir -p "$TMP/fakebig" "$TMP/pbig/src"
for f in jq git mktemp; do cp -P "$FAKE/$f" "$TMP/fakebig/$f"; done; ln -s "$BASH" "$TMP/fakebig/bash"
cat > "$TMP/fakebig/lizard" <<'LZ'
#!/usr/bin/env bash
echo 'NLOC,CCN,token,PARAM,length,location,file,function,long_name,start,end'
n=1; [ "${BIG:-}" = funcs ] && n=25000
awk -v n="$n" 'BEGIN { for (i = 1; i <= n; i++) printf "3,1,9,0,3,\"fn_%d@%d-%d@./src/a.ts\",\"./src/a.ts\",\"function_with_a_long_name_%d\",\"function_with_a_long_name_%d( )\",%d,%d\n", i, i, i, i, i, i, i }'
LZ
cat > "$TMP/fakebig/jscpd" <<'JS'
#!/usr/bin/env bash
out=""; while [ $# -gt 0 ]; do [ "$1" = --output ] && out="$2"; shift; done
mkdir -p "$out"
ls src | LC_ALL=C sort | jq -R -s --arg big "${BIG:-}" 'split("\n") | map(select(length > 0) | "src/" + .) as $f
  | {duplicates: (if $big == "clones" then [range(8000) | {lines: 2, fragment: "x", firstFile: {name: $f[0], start: 1, end: 2}, secondFile: {name: $f[1], start: 1, end: 2}}] else [] end),
     summary: {by: "lines", files: ((if $big == "dup" then $f else $f[0:2] end) | map({path: ., lines: 1}))}}' > "$out/jscpd-report.json"
JS
chmod +x "$TMP/fakebig/lizard" "$TMP/fakebig/jscpd"
long="$(printf 'x%.0s' {1..190})"
(cd "$TMP/pbig" && git init -q && printf 'export const a = 1\n' > src/a.ts && for i in $(seq 1 12000); do : > "src/f${i}_$long.ts"; done)
for row in "funcs .totals.functions 25000" "dup .totals.lines 12001" "clones .duplicates|length 8000"; do
  read -r tab path want <<<"$row"
  size="$(cd "$TMP/pbig" && BIG="$tab" PATH="$TMP/fakebig:/usr/bin:/bin" bash -c 'lizard; jscpd --output "$0" >/dev/null; cat "$0/jscpd-report.json"' "$TMP/sz-$tab" | wc -c)"
  out="$(cd "$TMP/pbig" && BIG="$tab" PATH="$TMP/fakebig:/usr/bin:/bin" "$SCAN" . --gate)"; rc=$?
  check "068 AC-1 oversized $tab table (${size} bytes > 2 MiB) → report written, gate exit, not 126" \
    '[ "$size" -gt 2097152 ] && [ "$rc" != 126 ] && [ "$rc" -le 2 ] && [ "$(jq -r "$path" <<<"$out")" = "$want" ]'
done

# Edge case: tools absent → not_run (never zero duplicates), --gate exits 2.
# The bare PATH mirrors /usr/bin and /bin minus every way to reach the tools, so
# the case holds on a runner whose /usr/bin carries npx or uvx.
mkdir -p "$TMP/bare"
for f in /usr/bin/* /bin/* "$(command -v jq)" "$(command -v git)"; do
  case "${f##*/}" in npx|uvx|lizard|jscpd|bash) continue ;; esac
  [ -e "$TMP/bare/${f##*/}" ] || ln -s "$f" "$TMP/bare/${f##*/}"
done
ln -s "$BASH" "$TMP/bare/bash"
out="$(cd "$TMP/p" && PATH="$TMP/bare" "$SCAN" . --gate)"; rc=$?
check "edge: tools absent → not_run and --gate exits 2" '[ "$rc" = 2 ] && [ "$(jq -r .tools.jscpd <<<"$out")" = not_run ]'

# Change 076: .specclaw/gate-baseline.json. jscpd is the AC-12 fake (one 20-line pair, over
# duplication_high); lizard prints the rows in $FUNCS. beta is over complexity_high (20).
mkdir -p "$TMP/fakebl" "$TMP/q/.specclaw"
for t in jq git mktemp python3; do ln -s "$(command -v "$t")" "$TMP/fakebl/$t"; done; ln -s "$BASH" "$TMP/fakebl/bash"
cp "$FAKE/jscpd" "$TMP/fakebl/jscpd"
printf '#!/usr/bin/env bash\necho NLOC,CCN,token,PARAM,length,location,file,function,long_name,start,end\ncat "$FUNCS"\n' > "$TMP/fakebl/lizard"
chmod +x "$TMP/fakebl/lizard"
cp -R "$TMP/p/src" "$TMP/p/.git" "$TMP/q/"
export FUNCS="$TMP/funcs.csv"
fn() { printf '%s,%s,90,1,%s,"%s@%s-%s@./src/a.ts","./src/a.ts","%s","%s( )",%s,%s\n' "$3" "$2" "$3" "$1" "$4" "$5" "$1" "$1" "$4" "$5"; }
fn beta 30 40 5 44 > "$FUNCS"
BL="$TMP/q/.specclaw/gate-baseline.json"
qs() { (cd "$TMP/q" && PATH="$TMP/fakebl:/usr/bin:/bin" "$SCAN" . "$@" 2>"$TMP/qs.err"); }
out="$(qs --gate)"; rc=$?
check "076 AC-5 no baseline file: --gate exits 1 with today's keys" '[ "$rc" = 1 ] && [ "$(jq -c "keys" <<<"$out")" = "[\"duplicates\",\"functions\",\"gate\",\"thresholds\",\"tools\",\"totals\"]" ]'
qs --write-baseline > /dev/null; rc=$?
check "076 --write-baseline keys each violation on tool, rule, file and symbol, no line" '[ "$rc" = 0 ] && grep -qF "{\"tool\": \"quality-scan\", \"rule\": \"complexity\", \"file\": \"src/a.ts\", \"symbol\": \"beta\", \"count\": 1}" "$BL" && grep -qF "{\"tool\": \"quality-scan\", \"rule\": \"duplicate\", \"file\": \"src/a.ts\", \"symbol\": \"src/b.ts\", \"count\": 1}" "$BL" && ! grep -q "start" "$BL"'
out="$(qs --gate)"; rc=$?
check "076 AC-2 baselined violations pass and are listed as baselined" '[ "$rc" = 0 ] && [ "$(jq -c "[.gate, (.baseline.baselined | length), .baseline.new, .baseline.stale]" <<<"$out")" = "[\"pass\",2,[],[]]" ]'
fn beta 30 40 50 89 > "$FUNCS"
check "076 AC-2 a baselined function moved to other lines stays baselined" '[ "$(qs --gate | jq -r .gate)" = pass ]'
{ fn beta 30 40 50 89; fn gamma 25 30 100 129; } > "$FUNCS"; out="$(qs --gate)"; rc=$?
check "076 AC-1 a new violation fails beside baselined ones" '[ "$rc" = 1 ] && [ "$(jq -c "[.gate, [.baseline.new[] | [.rule, .symbol]]]" <<<"$out")" = "[\"fail\",[[\"complexity\",\"gamma\"]]]" ]'
fn beta 30 130 50 179 > "$FUNCS"
check "076 AC-1 a baselined function breaking a second rule is new" '[ "$(qs --gate | jq -c "[.gate, [.baseline.new[] | .rule]]")" = "[\"fail\",[\"function_length\"]]" ]'
fn beta 3 40 5 44 > "$FUNCS"; out="$(qs --gate)"; rc=$?
check "076 AC-3 an entry that no longer occurs is stale and does not fail" '[ "$rc" = 0 ] && [ "$(jq -c "[.gate, [.baseline.stale[] | [.rule, .symbol, .count]]]" <<<"$out")" = "[\"pass\",[[\"complexity\",\"beta\",1]]]" ]'
printf '{"version": 1, "entries": []}\n' > "$BL"; fn beta 30 40 5 44 > "$FUNCS"
check "076 an empty baseline gives today's verdict" '[ "$(qs --gate | jq -r .gate)" = fail ]'
for bad in 'not json' '{"version": 2, "entries": []}' '{"version": 1, "entries": [{"tool": "quality-scan", "rule": "complexity"}]}' '{"version": 1, "entries": "all"}'; do
  printf '%s\n' "$bad" > "$BL"; cp "$BL" "$TMP/bl.before"
  out="$(qs --gate)"; rc=$?; qs --write-baseline > /dev/null; w=$?
  check "076 AC-4 malformed baseline fails closed (exit 2, named), write refused: $bad" '[ "$rc" = 2 ] && [ "$(jq -r .gate <<<"$out")" = baseline_error ] && grep -q "gate-baseline.json" "$TMP/qs.err" && [ "$w" = 2 ] && cmp -s "$BL" "$TMP/bl.before"'
done
check "076 without --gate the baseline is not read" '[ "$(qs | jq -r .gate)" = off ]'
rm "$BL"; out="$(cd "$TMP/q" && PATH="$TMP/bare" "$SCAN" . --write-baseline 2>/dev/null)"; rc=$?
check "076 --write-baseline refuses when a tool did not run" '[ "$rc" = 2 ] && [ ! -e "$BL" ]'
printf '{"version": 1, "entries": []}\n' > "$BL"; out="$(cd "$TMP/q" && PATH="$TMP/bare" "$SCAN" . --gate 2>/dev/null)"; rc=$?
check "076 a tool that did not run stays exit 2 with a baseline" '[ "$rc" = 2 ] && [ "$(jq -r .gate <<<"$out")" = not_run ]'
# The gate and the baseline read one rule list: each rule is written once, and a copy of the tool with
# that rule loosened fails on it with an empty baseline. duplication_high 99 keeps the fake clone quiet.
mkdir -p "$TMP/plug/bin"; ln -s "$PLUGIN_DIR/lib" "$TMP/plug/lib"
printf 'quality:\n  duplication_high: 99\n' > "$TMP/q/.specclaw/config.yaml"
while IFS='|' read -r rule pat rep row; do
  src="$(cat "$SCAN")"; printf '%s\n' "${src//"$pat"/"$rep"}" > "$TMP/plug/bin/qs"; chmod +x "$TMP/plug/bin/qs"
  eval "fn $row" > "$FUNCS"; printf '{"version": 1, "entries": []}\n' > "$BL"
  out="$(cd "$TMP/q" && PATH="$TMP/fakebl:/usr/bin:/bin" "$TMP/plug/bin/qs" . --gate 2>/dev/null)"; rc=$?
  check "076 one rule list for gate and baseline: $rule" '[ "$(grep -cF "$pat" "$SCAN")" = 1 ] && [ "$rc" = 1 ] && [ "$(jq -c "[.baseline.new[] | .rule]" <<<"$out")" = "[\"$rule\"]" ]'
done <<'ROWS'
complexity|.ccn > $th.complexity_high|.ccn > $th.complexity_warn|beta 15 40 5 44
function_length|.length > $th.function_length_high|.length > $th.function_length_warn|beta 3 100 5 104
duplicate|$pct > $th.duplication_high|$pct > $th.duplication_warn|beta 3 40 5 44
ROWS

echo
[ "$FAILS" -eq 0 ] && echo "All quality-scan tests passed." || echo "$FAILS failure(s)."
exit $((FAILS > 0))
