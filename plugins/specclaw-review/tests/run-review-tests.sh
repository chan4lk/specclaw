#!/usr/bin/env bash
# run-review-tests.sh — regression suite for specclaw-review (change 044-fast-review-loop).
#
# One case per acceptance criterion, AC-1..AC-17. Offline: the model backend is a
# stub (`review.backend: "cat <file>"`), so no network and no model call. jq-free.
# shellcheck disable=SC2016,SC2034,SC2329  # check() evals its single-quoted condition later, so the vars and helpers it reads look unused
set -uo pipefail

PLUGIN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO="$(cd "$PLUGIN_DIR/../.." && pwd)"
SR="$PLUGIN_DIR/bin/specclaw-review"
GUARD="$PLUGIN_DIR/hooks/guard-memory"
FAILS=0
ok() { echo "PASS: $1"; }
ko() { echo "FAIL: $1"; FAILS=$((FAILS + 1)); }
check() { if eval "$2"; then ok "$1"; else ko "$1"; fi; }

TMP="$(mktemp -d)"
if [ -n "${KEEP:-}" ]; then echo "TMP=$TMP"; else trap 'rm -rf "$TMP"' EXIT; fi
export PYTHONDONTWRITEBYTECODE=1 GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

# A repo on `main` with a change branch `feat` that edits helper_fn, which b.py calls.
# The change name carries regex/shell metacharacters on purpose.
CH='001-a.b[x]$'
mkrepo() {
  local d="$1"
  mkdir -p "$d/.specclaw/changes/$CH" && cd "$d" || exit 1
  git init -q -b main
  printf 'def helper_fn(a):\n    return a\n' > a.py
  printf 'from a import helper_fn\nhelper_fn(1)\n' > b.py
  printf 'presets: [python, nosuchpack]\ngit:\n  base_branch: main\nreview:\n  backend: "cat %s.out.json"\n  rule_overrides:\n    B9: minor\n  models:\n    round: small-m\n    final: big-m\n' "$d" > .specclaw/config.yaml
  echo '[]' > "$d.out.json"
  git add -A && git commit -qm init && git checkout -qb feat
  printf 'def helper_fn(a):\n    return a + 1\n' > a.py
  git commit -qam change
}
out_json() { printf '%s' "$1" > "$(git rev-parse --show-toplevel).out.json"; }
MAJOR='[{"severity":"major","rule":"B1","file":"a.py","line":2,"message":"off by one","scenario":"helper_fn(1) returns 2","in_delta":true}]'
MINOR='[{"severity":"minor","rule":"B10","file":"a.py","line":1,"message":"naming","in_delta":true}]'
field() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2]))' "$@"; }
RD=".specclaw/changes/$CH/review"

mkrepo "$TMP/r"

# AC-1: rulebook order, presets fallback, unknown pack note, repo rules, overrides.
mkdir -p .specclaw/review/rules && printf '## Repo\n- **R1** repo law\n' > .specclaw/review/rules/a-law.md
book="$("$SR" rules 2>"$TMP/notes")"
check "AC-1 base, then preset pack, then repo rules, then overrides" 'python3 - "$book" <<"PY"
import sys; b = sys.argv[1]
i = [b.index(s) for s in ("## Base rules", "## Python rules", "**R1** repo law", "## Severity overrides")]
assert i == sorted(i), i
assert "B9: at most minor" in b
PY'
check "AC-1 unknown pack is a note, not a failure" 'grep -q "nosuchpack" "$TMP/notes"'

# AC-2: classify skip vs review; risky path selects the final model.
check "AC-2 a code change classifies as review" '[ "$("$SR" classify | head -1)" = review ]'
git checkout -q -b recs main && mkdir -p .specclaw/x && echo r > .specclaw/x/r.md && echo d > NOTES.md && git add -A && git commit -qm recs
check "AC-2 records/docs-only classifies as skip" '[ "$("$SR" classify | head -1)" = skip ]'
git checkout -q feat

# AC-3: a major with a scenario → exit 1 and round-1.json; minors only → exit 0.
out_json "$MAJOR"; "$SR" run --change "$CH" >/dev/null; rc=$?
check "AC-3 major with scenario exits 1 and writes round-1.json" '[ "$rc" = 1 ] && [ -f "$RD/round-1.json" ] && [ "$(field "$RD/round-1.json" "d[\"model\"]")" = small-m ]'
out_json "$MINOR"; "$SR" run --change "$CH" >/dev/null; rc=$?
check "AC-3 minors only exits 0 and lands in follow-ups.md" '[ "$rc" = 0 ] && grep -q "naming" ".specclaw/changes/$CH/follow-ups.md"'

# AC-4: backend failure and unparsable output fail closed.
mkrepo "$TMP/r4"
printf 'presets: []\ngit:\n  base_branch: main\nreview:\n  backend: "false"\n' > .specclaw/config.yaml
"$SR" run --change "$CH" >/dev/null 2>&1; rc=$?
check "AC-4 backend failure exits 3, status not_run" '[ "$rc" = 3 ] && [ "$(field "$RD/round-1.json" "d[\"status\"]")" = not_run ]'
printf 'presets: []\ngit:\n  base_branch: main\nreview:\n  backend: "echo looks fine to me"\n' > .specclaw/config.yaml
"$SR" run --change "$CH" >/dev/null 2>&1; rc=$?
check "AC-4 prose with no JSON array exits 3, verdict never clean" '[ "$rc" = 3 ] && ! "$SR" verdict --change "$CH" >/dev/null'

# AC-5: calibration in code.
cd "$TMP/r" || exit 1
out_json '[{"severity":"major","rule":"B1","file":"a.py","line":2,"message":"no scenario"},
 {"severity":"major","rule":"B1","file":"README.md","line":1,"message":"doc","scenario":"x"},
 {"severity":"minor","rule":"B4","file":"a.py","line":5,"message":"dup one"},
 {"severity":"major","rule":"B4","file":"a.py","line":6,"message":"dup two","scenario":"x"},
 {"severity":"major","rule":"B6","file":"b.py","line":1,"message":"old","scenario":"x","in_delta":false}]'
"$SR" run --change "$CH" >/dev/null; rc=$?
last="$RD/round-$(find "$RD" -name "round-*.json" | wc -l | tr -d " ").json"
check "AC-5 scenario-less major and doc-file major become minor; dups collapse; pre-existing not counted" 'python3 - "$last" "$rc" <<"PY"
import json, sys
d = json.load(open(sys.argv[1])); f = {x["message"]: x for x in d["findings"]}
assert f["no scenario"]["severity"] == "minor" and f["doc"]["severity"] == "minor"
assert "dup one" not in f and f["dup two"]["severity"] == "major"
assert f["old"]["pre_existing"] is True
assert d["counts"]["major"] == 1 and sys.argv[2] == "1", (d["counts"], sys.argv[2])
PY'

# AC-6: --since excludes code merged from the base branch.
git checkout -q main && printf 'def base_only():\n    return 1\n' > c.py && git add c.py && git commit -qm base && git checkout -q feat
since="$(git rev-parse HEAD)"
git merge -q --no-edit main && printf 'def helper_fn(a):\n    return a + 2\n' > a.py && git commit -qam fix
cls="$("$SR" classify --since "$since")"
check "AC-6 --since lists the PR's own fix, not the merged base file" 'grep -q "a.py" <<<"$cls" && ! grep -q "c.py" <<<"$cls"'

# AC-7: impact set names the caller of the changed function.
out_json '[]'; "$SR" run --change "$CH" --since "$since" >/dev/null
last="$RD/round-$(find "$RD" -name "round-*.json" | wc -l | tr -d " ").json"
check "AC-7 impact set lists b.py (calls helper_fn)" 'grep -q "b.py" <<<"$(field "$last" "d[\"impact\"]")"'
printf '# helper_fn is only named here\nx = 1  # see helper_fn\n' > c.py && git add c.py && git commit -qm comment
check "AC-7 impact set skips files that name a changed symbol only in comments" 'python3 - "$PLUGIN_DIR/lib" "$PWD" <<"PY"
import sys; sys.path.insert(0, sys.argv[1]); import review_core as rc
cfg = rc.Config(sys.argv[2])
hits = rc.impact_set(cfg, rc.diff_text(cfg, ["a.py"]), {"a.py"})
assert "b.py" in hits and "c.py" not in hits, hits
PY'
check "AC-7 changed symbols: added/removed lines and their enclosing function, not context, locals or comments" 'python3 - "$PLUGIN_DIR/lib" <<"PY"
import sys; sys.path.insert(0, sys.argv[1]); import review_core as rc
d = "\n".join([
    "@@ -1,9 +1,9 @@ func hunkHeader(t *testing.T) {",
    " func contextOnly(t *testing.T) {",
    " }",
    "+func addedFunc(t *testing.T) {",
    "-def removed_fn(a):",
    "+\tconst localName = \"x\"",
    "+\tfn func(name string) error",
    "+// scripted asks fn first",
    "+x = 1  # def commented_fn(",
    " func neighbourAfter(t *testing.T) {",
    "@@ -40,3 +40,3 @@ func bodyChanged(t *testing.T) {",
    "-\treturn 1",
    "+\treturn 2",
])
got = rc.changed_symbols(d)
assert got == ["addedFunc", "removed_fn", "bodyChanged"], got
PY'

# AC-8: same rule+file open in two earlier rounds → exit 4.
mkrepo "$TMP/r8"
out_json "$MAJOR"; "$SR" run --change "$CH" >/dev/null; "$SR" run --change "$CH" >/dev/null; "$SR" run --change "$CH" >/dev/null; rc=$?
v="$("$SR" verdict --change "$CH")"
check "AC-8 third round with the same finding escalates (exit 4)" '[ "$rc" = 4 ] && grep -q ESCALATE <<<"$v"'

# AC-9: verdict only with a clean final pass at HEAD; records-only commits keep it; code invalidates it.
mkrepo "$TMP/r9"
out_json '[]'; "$SR" run --change "$CH" >/dev/null
check "AC-9 clean round without a final pass is not OK" '! "$SR" verdict --change "$CH" >/dev/null'
"$SR" run --change "$CH" --final >/dev/null
check "AC-9 clean final pass at HEAD is OK and used the final model" '"$SR" verdict --change "$CH" >/dev/null && [ "$(field "$RD/round-2.json" "d[\"model\"]")" = big-m ]'
git add -A && git commit -qm records
check "AC-9 records-only commit after the final pass keeps it OK" '"$SR" verdict --change "$CH" >/dev/null'
echo 'x = 1' >> b.py && git commit -qam code
check "AC-9 code commit after the final pass makes it not OK" '! "$SR" verdict --change "$CH" >/dev/null'

# AC-10: memory dedupe, budget bound at 5000 entries, compact cap.
check "AC-10 memory dedupe, budget and compaction" 'python3 - "$PLUGIN_DIR/lib" "$TMP/mem" <<"PY"
import sys; sys.path.insert(0, sys.argv[1]); import review_memory as m
d = sys.argv[2]
m.put(d, [{"rule": "B1", "file": "a.py", "message": "same lesson here", "severity": "major"}], "001-x")
r = m.put(d, [{"rule": "B1", "file": "a.py", "message": "same lesson here", "severity": "major"}], "001-x")
assert r == {"added": 0, "bumped": 1, "total": 1}, r
m.put(d, [{"rule": "B%d" % i, "file": "src/f%d.py" % i, "message": "lesson %d " % i + "x" * 200, "severity": "major"} for i in range(5000)], "001-x")
q = m.query(d, ["src/f1.py"], budget=300, k=50)
assert 0 < (len(q) + 3) // 4 <= 300, len(q)
m.mark(d, {e["fp"] for e in m.load(d)[:10]}, "retired", change="001-x")
r = m.compact(d, d, max_entries=100, change="001-x")
assert r["after"] == 100 and not any(e["status"] == "retired" for e in m.load(d))
PY'

# AC-11: guard hook deny matrix.
deny() { printf '%s' "$1" | python3 "$GUARD" | grep -q '"deny"'; }
MP=/p/.specclaw/review-memory/findings.jsonl
all_denied=1
for t in Read Edit Write MultiEdit NotebookEdit; do deny "{\"tool_name\":\"$t\",\"tool_input\":{\"file_path\":\"$MP\"}}" || all_denied=0; done
deny "{\"tool_name\":\"Grep\",\"tool_input\":{\"pattern\":\"x\",\"path\":\"$MP\"}}" || all_denied=0
deny '{"tool_name":"Glob","tool_input":{"pattern":".specclaw/review-memory/*"}}' || all_denied=0
deny "{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"cat $MP\"}}" || all_denied=0
check "AC-11 every file tool and a Bash read on the memory path are denied" '[ "$all_denied" = 1 ]'
check "AC-11 unrelated path and git add of the file are allowed" '! deny "{\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":\"/p/a.py\"}}" && ! deny "{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git add $MP\"}}"'
check "AC-11 deny reason names memory_query" 'printf "%s" "{\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":\"$MP\"}}" | python3 "$GUARD" | grep -q memory_query'

# AC-12: MCP server over stdio.
cd "$TMP/r" || exit 1
mcp="$(printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}' \
  '{"jsonrpc":"2.0","method":"notifications/initialized"}' '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
  '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"memory_query","arguments":{"files":["a.py"]}}}' \
  | python3 "$PLUGIN_DIR/mcp/server.py")"
check "AC-12 initialize, tools/list (10 tools), memory_query call" 'python3 - "$mcp" <<"PY"
import json, sys
r = [json.loads(l) for l in sys.argv[1].splitlines()]
assert [x["id"] for x in r] == [1, 2, 3]
assert r[0]["result"]["protocolVersion"] == "2025-06-18"
assert len(r[1]["result"]["tools"]) == 10
assert "off by one" in r[2]["result"]["content"][0]["text"] and r[2]["result"]["isError"] is False
PY'

# AC-13: learn is dry-run by default; --apply writes; --import needs --apply.
mkdir -p .specclaw/changes/002-other .specclaw/changes/003-third
out_json "$MAJOR"; "$SR" run --change 002-other >/dev/null; "$SR" run --change 003-third >/dev/null   # the same lesson in 3 changes → a learn candidate (061)
"$SR" learn >/dev/null
check "AC-13 learn dry-run writes nothing" '[ ! -f .specclaw/review/rules/learned.md ]'
fp="$("$SR" learn | sed -nE 's/^- fp ([0-9a-f]+).*/\1/p' | head -1)"
"$SR" learn --apply "$fp" --change "$CH" >/dev/null
check "AC-13 learn --apply writes learned.md and marks the lesson ruled" 'grep -q "\*\*L1\*\*" .specclaw/review/rules/learned.md && ! "$SR" learn | grep -q "$fp"'
printf '# Pitfalls\n- never X\n' > "$TMP/PITFALLS.md"
"$SR" learn --import "$TMP/PITFALLS.md" >/dev/null
check "AC-13 import is dry-run without --apply" '[ ! -f .specclaw/review/rules/imported-PITFALLS.md ]'
"$SR" learn --import "$TMP/PITFALLS.md" --apply >/dev/null
check "AC-13 import --apply copies with a source header" 'grep -q "imported by specclaw-review" .specclaw/review/rules/imported-PITFALLS.md'

# AC-14: stats.
st="$("$SR" stats)"
check "AC-14 stats prints median rounds and per-model rates" 'grep -q "median rounds" <<<"$st" && grep -q "model small-m" <<<"$st"'

# AC-15: lazy init is idempotent.
mkrepo "$TMP/r15"
"$SR" init >/dev/null; "$SR" init >/dev/null
check "AC-15 rules dir, memory dir, one .gitattributes line, claude rule" '[ -d .specclaw/review/rules ] && [ -d .specclaw/review-memory ] && [ "$(grep -cx "\*.jsonl merge=union" .specclaw/review-memory/.gitattributes)" = 1 ] && [ ! -e .gitattributes ] && [ "$(git check-attr merge .specclaw/review-memory/x.jsonl | sed "s/.*: //")" = union ] && [ -f .claude/rules/specclaw-review-memory.md ]'

# AC-16: core PR body carries the line only when the plugin is on PATH; docs carry the guarded step.
body_fn() { sed -n '/^build_pr_body() {/,/^}/p' "$REPO/plugins/specclaw/bin/specclaw-pr"; }
check "AC-16 specclaw-pr review line is guarded and appended to the Verdict line" 'body_fn | grep -q "command -v specclaw-review" && body_fn | grep -q "\*\*Verdict:\*\* \${verdict}\${review_line}"'
check "AC-16 azdo-pr carries the same guarded line" 'grep -q "command -v specclaw-review" "$REPO/plugins/specclaw-sync/bin/specclaw-azdo-pr"'
check "AC-16 lean+full verify/pr docs mention the guarded step" 'for f in skills/verify/SKILL.md skills/pr/SKILL.md references/full/verify.md references/full/pr.md; do grep -q "command -v specclaw-review" "$REPO/plugins/specclaw/$f" || exit 1; done'

# AC-17: packaging — both manifests, both marketplaces, one shared version.
check "AC-17 specclaw-review packaged at the shared version" 'python3 - "$REPO" <<"PY"
import glob, json, sys
r = sys.argv[1]
cl = json.load(open(r + "/plugins/specclaw-review/.claude-plugin/plugin.json"))
cx = json.load(open(r + "/plugins/specclaw-review/.codex-plugin/plugin.json"))
mk = json.load(open(r + "/.claude-plugin/marketplace.json"))["plugins"]
ag = json.load(open(r + "/.agents/plugins/marketplace.json"))["plugins"]
assert "specclaw-review" in [p["name"] for p in mk] and "specclaw-review" in [p["name"] for p in ag]
vs = {json.load(open(f))["version"] for f in glob.glob(r + "/plugins/*/.c*-plugin/plugin.json")} | {p["version"] for p in mk}
assert len(vs) == 1 and cl["version"] == cx["version"], vs
assert json.load(open(r + "/plugins/specclaw-review/.mcp.json"))["mcpServers"]["specclaw-review"]["command"] == "python3"
PY'

# AC-19..AC-22: passes, tools, live governance, docs visible. A stub backend logs each call's stdin and
# answers per pass (the design pass's instruction says "Focus ONLY on design").
mkrepo "$TMP/r19"
cat > "$TMP/stub.py" <<'PY'
import sys, json, os
d = sys.argv[1]; s = sys.stdin.read()
n = len([f for f in os.listdir(d) if f.startswith("call-")]) + 1
open(os.path.join(d, f"call-{n}.txt"), "w").write(s)
design = "Focus ONLY on design" in s
print(json.dumps([{"severity": "major", "rule": "D1" if design else "B1", "file": "a.py", "line": 3 if design else 2,
                   "message": ("[design] " if design else "") + "same issue", "scenario": "x", "in_delta": True},
                  {"severity": "major", "rule": "B1", "file": "README.md", "line": 1, "message": "doc", "scenario": "x"}]))
PY
mkdir -p "$TMP/calls"
printf 'presets: []\ngit:\n  base_branch: main\nreview:\n  backend: "python3 %s/stub.py %s/calls"\n  passes: [review, design]\n  governance: ["GOV*.md"]\n' "$TMP" "$TMP" > .specclaw/config.yaml
printf '# Governance\n- G1 first law\n' > GOV-law.md && printf '# Readme\nusage: helper_fn adds one\n' > README.md
printf 'def helper_fn(a):\n    return a + 3\n' > a.py && git add -A && git commit -qm "code + readme"
"$SR" run --change "$CH" >/dev/null
last="$RD/round-1.json"
check "AC-19 two passes, two backend calls, findings tagged and collapsed across passes" 'python3 - "$last" "$TMP/calls" <<"PY"
import json, os, sys
d = json.load(open(sys.argv[1])); calls = sorted(os.listdir(sys.argv[2]))
assert len(calls) == 2 and d["passes"] == ["review", "design"], (calls, d.get("passes"))
code = [f for f in d["findings"] if f["file"] == "a.py"]
assert len(code) == 1 and code[0]["pass"] in ("review", "design"), code
PY'
check "AC-19 two passes naming the same symbol in one file collapse even lines apart" 'python3 - "$PLUGIN_DIR/lib" <<"PY"
import sys; sys.path.insert(0, sys.argv[1]); import review_core as rc
class C(rc.Config):
    def __init__(self): self.review = {}
f = [{"severity": "major", "rule": "B3", "file": "x.py", "line": 185, "message": "`load_rows` hides it", "scenario": "s", "pass": "review"},
     {"severity": "major", "rule": "B5", "file": "x.py", "line": 193, "message": "`load_rows(q)` returns newest", "scenario": "s", "pass": "design"},
     {"severity": "major", "rule": "B5", "file": "x.py", "line": 300, "message": "`other_fn` breaks", "scenario": "s", "pass": "design"}]
assert len(rc.calibrate(C(), f)) == 2
PY'
check "AC-24 severity: project keeps a scenario-less major and drops the scenario gate from the prompt" 'python3 - "$PLUGIN_DIR/lib" <<"PY"
import sys; sys.path.insert(0, sys.argv[1]); import review_core as rc
class C(rc.Config):
    def __init__(self, review): self.review = review
f = lambda: [{"severity": "major", "rule": "law", "file": "x.py", "line": 1, "message": "m"}]
assert rc.calibrate(C({"severity": "project"}), f())[0]["severity"] == "major"
assert rc.calibrate(C({}), f())[0]["severity"] == "minor"
assert rc.calibrate(C({"governance": ["CLAUDE.md"]}), f())[0]["severity"] == "major"   # governance → project by default
assert rc.calibrate(C({"governance": ["CLAUDE.md"], "severity": "plugin"}), f())[0]["severity"] == "minor"
assert "REQUIRED" not in rc.build_prompt(C({"severity": "project"}), "d", {}, [], False, "x")
PY'
check "AC-20 default backend argv: tools, turns, system file, dontAsk; none → --tools \"\"" 'python3 - "$PLUGIN_DIR/lib" <<"PY"
import sys; sys.path.insert(0, sys.argv[1]); import review_core as rc, json
class C(rc.Config):
    def __init__(self, review): self.review = review
a, inline = rc.backend_argv(C({"tools": "Read,Grep,Glob"}), "opus", "/s.md")
j = " ".join(a)
assert not inline and "--allowedTools Read,Grep,Glob" in j and "--max-turns 12" in j
assert "--append-system-prompt-file /s.md" in j and "--permission-mode dontAsk" in j and "Read(~/.claude/**)" in j
assert json.loads(a[a.index("--settings") + 1]) == {"disableAllHooks": True}   # plugin Stop hooks must not add a turn after the findings
a, _ = rc.backend_argv(C({}), "haiku", "/s.md")
assert rc.parse_block("review:\n  models: { round: opus, final: \"sonnet\" }\n", "review")["models"] == {"round": "opus", "final": "sonnet"}
assert a[a.index("--tools") + 1] == "" and a[a.index("--max-turns") + 1] == "1"
PY'
check "AC-20 the prompt states the turn budget the backend runs with, and to report the unverified as minors" 'python3 - "$PLUGIN_DIR/lib" <<"PY"
import sys; sys.path.insert(0, sys.argv[1]); import review_core as rc
class C(rc.Config):
    def __init__(self, review): self.review = review
p = rc.build_prompt(C({"tools": "Read,Grep"}), "d", {}, [], True, "x")
assert "12 turns" in p and "at most 9 tool calls" in p and "not verified:" in p, p
p = rc.build_prompt(C({"tools": "Read,Grep", "max_turns": 20}), "d", {}, [], True, "x")
a, _ = rc.backend_argv(C({"tools": "Read,Grep", "max_turns": 20}), "opus", "/s.md")
assert "20 turns" in p and "at most 17 tool calls" in p and a[a.index("--max-turns") + 1] == "20"
assert "tool calls" not in rc.build_prompt(C({}), "d", {}, [], True, "x")   # no tools: one turn, no budget to state
PY'
check "AC-20 the backend runs with SPECCLAW_NESTED=review, so specclaw's managed hooks stand down" 'python3 - "$PLUGIN_DIR/lib" <<"PY"
import sys, types; sys.path.insert(0, sys.argv[1]); import review_core as rc, review_backend as rb
class C(rc.Config):
    def __init__(self): self.review = {}; self.root = "."
seen = {}
def run(argv, **kw):
    seen.update(kw.get("env") or {})
    return types.SimpleNamespace(returncode=0, stdout="[]", stderr="")
rb.subprocess.run = run
rb.shutil.which = lambda c: c   # the stub runs nothing: claude need not be installed
assert rb.call_backend(C(), "haiku", "sys", "p") == [] and seen.get("SPECCLAW_NESTED") == "review" and "PATH" in seen
PY'
check "AC-21 governance file is in the rulebook, read live" '"$SR" rules 2>/dev/null | grep -q "G1 first law" && printf "# Governance\n- G2 edited law\n" > GOV-law.md && "$SR" rules 2>/dev/null | grep -q "G2 edited law"'
check "AC-22 README hunk is in the reviewed diff; a README finding is capped at minor" 'grep -q "helper_fn adds one" "$TMP/calls/call-1.txt" && [ "$(field "$last" "[f[\"severity\"] for f in d[\"findings\"] if f[\"file\"]==\"README.md\"][0]")" = minor ]'
git checkout -q -- GOV-law.md && git checkout -q -b docs-only main && echo "more" >> NOTES.md && git add -A && git commit -qm docs
check "AC-22 a docs-only change classifies as skip" '[ "$("$SR" classify | head -1)" = skip ]'

# Review fixes (044 verify): option injection, fail-closed parsing, rebased final pass, one count per change.
mkrepo "$TMP/rf"
check "since that looks like an option is refused before git sees it" '! "$SR" classify --since "--output=$TMP/pwned" >/dev/null 2>&1 && [ ! -e "$TMP/pwned" ]'
out_json '[{"severity":"critical","file":"a.py","line":1,"message":"x","scenario":"s"},{"severity":"major","message":"no file","scenario":"s"}]'
"$SR" run --change "$CH" >/dev/null; rc=$?
check "an unknown severity or a missing file is kept (fail closed), never dropped" '[ "$rc" = 1 ] && [ "$(field "$RD/round-1.json" "\",\".join(sorted(f[\"severity\"] for f in d[\"findings\"]))")" = "blocker,major" ]'
"$SR" run --change "$CH" >/dev/null
check "a finding still open next round is not counted again in memory" 'python3 - "$PLUGIN_DIR/lib" "$TMP/rf/.specclaw/review-memory" <<"PY"
import sys; sys.path.insert(0, sys.argv[1]); import review_memory as m
assert all(e["count"] == 1 for e in m.load(sys.argv[2])), m.load(sys.argv[2])
PY'
out_json '[]'; "$SR" run --change "$CH" --final >/dev/null
git commit -q --amend -m "rewritten" --allow-empty
v="$("$SR" verdict --change "$CH")"; vrc=$?
check "a final pass lost to a rebase is exit 1 with a reason, not exit 2" '[ "$vrc" = 1 ] && grep -q "not in HEAD" <<<"$v"'
check "the guard allows the specclaw-review-memory rule file and guards a configured memory_dir" '! deny "{\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":\"/p/.claude/rules/specclaw-review-memory.md\"}}" && printf "review:\n  memory_dir: .specclaw/lessons\n" > .specclaw/config.yaml && deny "{\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":\"/p/.specclaw/lessons/findings.jsonl\"}}"'

# AC-25/AC-26: discover is a read-only scan of the repo's own governance.
mkrepo "$TMP/r25"
mkdir -p docs/adr docs/plans tests/fixtures/x node_modules/pkg .specclaw/changes/old .claude/skills/s
printf '# Law\nA not-run check is a blocker.\n' > CLAUDE.md
printf '# Agents\n' > AGENTS.md
printf '# Conventions\n' > docs/plans/CODE-CONVENTIONS.md
printf '# Pitfalls\n' > docs/plans/REVIEW-PITFALLS.md
printf '# ADR 1\n' > docs/adr/0001-x.md
for f in tests/fixtures/x/CLAUDE.md node_modules/pkg/CLAUDE.md .specclaw/changes/old/CLAUDE.md .claude/skills/s/AGENTS.md; do echo x > "$f"; done
printf 'pitfalls = 1\n' > review_pitfalls.py
git add -A && git -c core.autocrlf=false commit -qm docs
before="$(git status --porcelain | wc -l)"
disc="$("$SR" discover)"
check "AC-25 governance found by category; fixtures, vendor, change records, skills and code excluded" 'python3 - "$disc" <<"PY"
import sys; d = sys.argv[1]
for p in ("- CLAUDE.md", "- AGENTS.md", "- docs/plans/CODE-CONVENTIONS.md", "- docs/plans/REVIEW-PITFALLS.md", "- docs/adr/0001-x.md"):
    assert p in d, p
for p in ("fixtures", "node_modules", "changes/old", ".claude/skills", "review_pitfalls.py"):
    assert p not in d, p
assert d.index("## decisions") < d.index("docs/adr/0001-x.md")
PY'
check "AC-25 severity flagged; suggested block names governance but not ADRs; nothing written" 'grep -q "defines severity" <<<"$disc" && grep -q "\"CLAUDE.md\"" <<<"$disc" && ! grep -q "\"docs/adr" <<<"$disc" && [ "$(git status --porcelain | wc -l)" = "$before" ]'
printf 'presets: []\ngit:\n  base_branch: main\nreview:\n  governance_budget: 10\n' > .specclaw/config.yaml
check "AC-26 over budget warns; --json is valid JSON" '"$SR" discover | grep -q WARNING && "$SR" discover --json | python3 -c "import json,sys; d=json.load(sys.stdin); assert d[\"over_budget\"] is True"'

# 061 AC-3..AC-6: fix proof. The previous round's majors stay open unless the tests the fix added or changed
# fail on the pre-fix commit and pass on HEAD, each run in a clean worktree.
fpround() {  # $1 repo, $2 test_command ('' for none), $3 review.fix_proof (default block); leaves round 1 open on MAJOR at H1
  mkrepo "$1"
  printf '  fix_proof: %s\n' "${3:-block}" >> .specclaw/config.yaml
  [ -n "$2" ] && printf '  test_command: "%s"\n' "$2" >> .specclaw/config.yaml
  git commit -qam cfg
  out_json "$MAJOR"; "$SR" run --change "$CH" >/dev/null; H1="$(git rev-parse HEAD)"
}
fix() { printf 'def helper_fn(a):\n    return a + 2\n' > a.py; git add -A; git commit -qm "fix"; }
proof() { field "$RD/round-$1.json" "d.get(\"fix_proof\", {}).get(\"$2\")"; }
carried() { field "$RD/round-$1.json" "sum(1 for f in d[\"findings\"] if f.get(\"carried\"))"; }

fpround "$TMP/fp1" ""
fix; out_json '[]'; out="$("$SR" run --change "$CH" --since "$H1")"; rc=$?
check "AC-3 no test_command: not proven, the major is carried, exit 1" '[ "$rc" = 1 ] && [ "$(proof 2 status)" = not_proven ] && proof 2 reason | grep -q test_command && [ "$(carried 2)" = 1 ] && field "$RD/round-2.json" "d[\"findings\"][0][\"carried\"]" | grep -q "^fix not proven: no review.test_command" && grep -q "fix-proof (block): not proven: " <<<"$out"'

fpround "$TMP/fp2" "sh {files}"
mkdir -p tests && echo 'grep -q "a + 2" a.py' > tests/check_fix.sh && fix
out_json '[]'; "$SR" run --change "$CH" --since "$H1" >/dev/null; rc=$?
check "AC-4 a test that fails on the pre-fix commit and passes on HEAD proves the fix; the round is clean" '[ "$rc" = 0 ] && [ "$(proof 2 status)" = proven ] && [ "$(proof 2 base)" = "$H1" ] && [ "$(carried 2)" = 0 ] && [ -z "$(git worktree list | sed 1d)" ]'

fpround "$TMP/fp7" ""
out_json '[{"severity":"major","rule":"B1","file":"a.py","line":2,"message":"off by one","scenario":"s","in_delta":true},{"severity":"major","rule":"B6","file":"b.py","line":2,"message":"unchecked call","scenario":"s","in_delta":true}]'
"$SR" run --change "$CH" >/dev/null; H2="$(git rev-parse HEAD)"
fix; out_json '[{"severity":"major","rule":"B6","file":"b.py","line":2,"message":"unchecked call","scenario":"s","in_delta":true}]'
"$SR" run --change "$CH" --since "$H2" >/dev/null; rc=$?
check "redesign: block, not proven re-opens every major the reviewer closed; a re-reported one is not doubled" '[ "$rc" != 0 ] && [ "$(field "$RD/round-3.json" "len(d[\"findings\"])")" = 2 ] && [ "$(field "$RD/round-3.json" "\",\".join(f[\"file\"] for f in d[\"findings\"] if f.get(\"carried\", \"\").startswith(\"fix not proven: \"))")" = a.py ]'

fpround "$TMP/fp3" "sh {files}"
mkdir -p tests && echo 'exit 0' > tests/check_fix.sh && fix
out_json '[]'; "$SR" run --change "$CH" --since "$H1" >/dev/null; rc=$?
check "AC-5 a test that already passes on the pre-fix commit proves nothing: the proof failed" '[ "$rc" = 1 ] && [ "$(proof 2 status)" = failed ] && proof 2 reason | grep -q "pass on the pre-fix commit" && [ "$(carried 2)" = 1 ] && field "$RD/round-2.json" "d[\"findings\"][0][\"carried\"]" | grep -q "^fix proof failed: the changed tests pass on the pre-fix commit"'
echo 'exit 1' > tests/check_fix.sh && git commit -qam "test fails" && H2="$(git rev-parse HEAD)"
"$SR" run --change "$CH" --since "$H2" >/dev/null; rc=$?
check "AC-5 a test that fails on HEAD is not proven, not failed (and the pre-fix commit is still H1)" '[ "$rc" != 0 ] && [ "$(proof 3 status)" = not_proven ] && proof 3 reason | grep -q "fail on HEAD" && [ "$(proof 3 base)" = "$H1" ]'
fpround "$TMP/fp4" "sh {files}"
fix; out_json '[]'; "$SR" run --change "$CH" --since "$H1" >/dev/null; rc=$?
check "AC-5 no added or changed test file is not proven" '[ "$rc" = 1 ] && proof 2 reason | grep -q "no test file"'

H2="$(git rev-parse HEAD)"
mkdir -p tests && echo 'grep -q "a + 2" a.py' > tests/check_fix.sh && git add -A && git commit -qm "test"
"$SR" run --change "$CH" --since "$H2" >/dev/null; rc=$?
check "AC-6 a test added a round later is checked against the first pre-fix commit" '[ "$rc" = 0 ] && [ "$(proof 3 status)" = proven ] && [ "$(proof 3 base)" = "$H1" ]'

# A test-only round after a proven one: round 1's fix changed the code, round 2 proved it and found a
# test gap, round 3 changes only the test. Its pre-fix commit already holds the code fix, so the test
# is run on the code before the change instead.
fptestonly() {  # $1 repo, $2 the test round 3 writes; leaves round 3's rc in $rc
  fpround "$1" "sh {files}"
  mkdir -p tests && echo 'grep -q "a + 2" a.py' > tests/check_fix.sh && fix
  out_json '[{"severity":"major","rule":"B2","file":"tests/check_fix.sh","line":1,"message":"weak test","scenario":"s","in_delta":true}]'
  "$SR" run --change "$CH" --since "$H1" >/dev/null; H2="$(git rev-parse HEAD)"
  echo "$2" > tests/check_fix.sh && git commit -qam "test only"
  out_json '[]'; "$SR" run --change "$CH" --since "$H2" >/dev/null; rc=$?
}
fptestonly "$TMP/fpt1" 'grep -qx "    return a + 2" a.py'
check "fix proof: a test-only round is proven on the code before the change" '[ "$(proof 2 status)" = proven ] && [ "$rc" = 0 ] && [ "$(proof 3 status)" = proven ] && [ "$(proof 3 base)" = "$H2" ] && [ "$(proof 3 against)" = "$(git merge-base main HEAD)" ] && [ "$(carried 3)" = 0 ]'
fptestonly "$TMP/fpt2" 'grep -q "return a" a.py'
check "fix proof: a test-only round whose test passes before the change too failed the proof" '[ "$rc" = 1 ] && [ "$(proof 3 status)" = failed ] && [ "$(carried 3)" = 1 ]'

# 075: the proof runs only the tests this change touched. After the branch merges main, base..HEAD also
# holds main's tests; main's test here fails and leaves a marker if it runs at all.
printf 'for f; do sh "$f" || exit 1; done\n' > "$TMP/each.sh"
fpround "$TMP/fpmo" "sh $TMP/each.sh {files}"
mkdir -p tests && echo 'grep -q "a + 2" a.py' > tests/check_fix.sh && fix
git checkout -q main && mkdir -p tests && printf 'touch "%s"\nexit 1\n' "$TMP/fpmo.main-test-ran" > tests/main_only.sh
git add tests/main_only.sh && git commit -qm "main: its own test" && git checkout -q feat && git merge -q --no-edit main
out_json '[]'; "$SR" run --change "$CH" --since "$H1" >/dev/null; rc=$?
check "fix proof after a merge of main runs only the tests this change touched" '[ -f tests/main_only.sh ] && [ "$(git rev-list --count --merges "$H1..HEAD")" = 1 ] && [ "$rc" = 0 ] && [ "$(proof 2 status)" = proven ] && [ "$(field "$RD/round-2.json" "\",\".join(d[\"fix_proof\"][\"tests\"])")" = tests/check_fix.sh ] && [ ! -e "$TMP/fpmo.main-test-ran" ]'
# Whether the fix changed code is judged on the change's own files too. A round that changed only a test,
# next to code that is not the change's own, is a test-only round run on the code before the change.
for how in cherry-pick revert; do
  fpround "$TMP/fpc-$how" "sh {files}"
  case $how in
    cherry-pick)  # main's code reaches the branch as a non-merge commit, then a merge of main
      git checkout -q main && echo 'x = 1' > c.py && git add c.py && git commit -qm "main: c.py" && git checkout -q feat
      git cherry-pick -x main >/dev/null && git merge -q --no-edit main; other=c.py ;;
    revert)  # code the change had not touched at the pre-fix commit, changed and changed back
      echo '# later' >> b.py && git commit -qam "b.py" && git revert --no-edit HEAD >/dev/null; other=b.py ;;
  esac
  mkdir -p tests && echo 'grep -q "a + 1" a.py' > tests/check_fix.sh && git add tests && git commit -qm "test only"
  out_json '[]'; "$SR" run --change "$CH" --since "$H1" >/dev/null; rc=$?
  # The other file is in the round's own commits, so only the own-files rule keeps it from counting as a code fix.
  check "fix proof: a test-only round beside code that is not the change's own ($how) runs on the code before the change" 'git log --no-merges --first-parent --name-only --format= "$H1..HEAD" | grep -qx "$other" && [ "$rc" = 0 ] && [ "$(proof 2 status)" = proven ] && [ "$(proof 2 against)" = "$(git merge-base main HEAD)" ]'
done
# The own-files rule for the tests: a base-branch test that reaches the branch as a non-merge commit (a
# cherry-pick) is in the round's own commits but is not the change's own, so it never runs.
fpround "$TMP/fpct" "sh $TMP/each.sh {files}"
git checkout -q main && mkdir -p tests && printf 'touch "%s"\nexit 1\n' "$TMP/fpct.main-test-ran" > tests/main_only.sh
git add tests && git commit -qm "main: its own test" && git checkout -q feat && git cherry-pick -x main >/dev/null && git merge -q --no-edit main
mkdir -p tests && echo 'grep -q "a + 1" a.py' > tests/check_fix.sh && git add tests && git commit -qm "test only"
out_json '[]'; "$SR" run --change "$CH" --since "$H1" >/dev/null; rc=$?
check "fix proof: a base-branch test cherry-picked onto the branch is not the change's own and never runs" 'git log --no-merges --first-parent --name-only --format= "$H1..HEAD" | grep -qx tests/main_only.sh && [ "$rc" = 0 ] && [ "$(proof 2 status)" = proven ] && [ "$(field "$RD/round-2.json" "\",\".join(d[\"fix_proof\"][\"tests\"])")" = tests/check_fix.sh ] && [ ! -e "$TMP/fpct.main-test-ran" ]'
# A fix that takes a file the change had touched out of the net diff (back to the base branch's content, or
# gone) still changed code: the change had touched it at the pre-fix commit, so the proof runs on that commit.
# Each row ends with $H1 as the pre-fix commit of the round under test ($r) and a test that passes only on HEAD.
for how in checkout revert deleted earlier; do
  fpround "$TMP/fpr-$how" "sh {files}"; r=2; gone=a.py
  case $how in
    checkout)  # restored from main by checkout
      git checkout main -- a.py; t='grep -qx "    return a" a.py' ;;
    revert)  # restored by a revert of the change's own commit
      git revert --no-edit "$(git log --format=%H --grep='^change$' main..HEAD)" >/dev/null; t='grep -qx "    return a" a.py' ;;
    deleted)  # a file the change added before the pre-fix commit, deleted by the fix
      echo 'x = 1' > new.py && git add new.py && git commit -qm "add new.py"
      out_json "$MAJOR"; "$SR" run --change "$CH" >/dev/null; H1="$(git rev-parse HEAD)"; r=3
      git rm -q new.py; gone=new.py; t='[ ! -e new.py ]' ;;
    earlier)  # b.py: untouched before round 1, first touched by round 2's proven fix, restored by round 3's fix
      H0="$H1"; printf 'from a import helper_fn\nhelper_fn(2)\n' > b.py
      mkdir -p tests && echo 'grep -qx "helper_fn(2)" b.py' > tests/check_fix.sh && git add -A && git commit -qm "fix b.py"
      out_json '[{"severity":"major","rule":"B6","file":"b.py","line":2,"message":"unchecked call","scenario":"s","in_delta":true}]'
      "$SR" run --change "$CH" --since "$H1" >/dev/null; H1="$(git rev-parse HEAD)"; r=3
      git checkout main -- b.py; gone=b.py; t='grep -qx "helper_fn(1)" b.py' ;;
  esac
  mkdir -p tests && echo "$t" > tests/check_fix.sh && git add -A && git commit -qm "fix ($how)"
  out_json '[]'; "$SR" run --change "$CH" --since "$H1" >/dev/null; rc=$?
  check "fix proof: a fix that takes a change's file out of the net diff ($how) runs on the pre-fix commit" '[ -z "$(git diff main HEAD -- "$gone")" ] && { [ "$how" != earlier ] || { [ "$(proof 2 status)" = proven ] && [ -z "$(git diff main "$H0" -- b.py)" ]; }; } && [ "$rc" = 0 ] && [ "$(proof $r status)" = proven ] && [ "$(proof $r against)" = "$H1" ]'
done
# Fail closed: no merge-base means the change's own tests are unknown, so nothing runs and nothing is proven.
for how in missing unrelated; do
  fpround "$TMP/fpmb-$how" "sh {files}"
  mkdir -p tests && echo 'grep -q "a + 2" a.py' > tests/check_fix.sh && fix
  case $how in
    missing) perl -pi -e 's/base_branch: main/base_branch: nosuch/' .specclaw/config.yaml && git commit -qam "no base branch" ;;
    unrelated) git checkout -q --orphan other && git commit -qm "unrelated history" && git branch -qf main other && git checkout -q feat ;;
  esac
  out_json '[]'; "$SR" run --change "$CH" --since "$H1" >/dev/null; rc=$?
  check "fix proof with no merge-base ($how base branch) is not proven, says why, runs nothing and carries the major" '[ "$rc" = 1 ] && [ "$(proof 2 status)" = not_proven ] && proof 2 reason | grep -q "merge-base" && [ "$(proof 2 tests)" = "[]" ] && [ "$(carried 2)" = 1 ]'
done

fpround "$TMP/fp5" "sh {files}"
fix; out_json '[]'; "$SR" run --change "$CH" --since "$H1" >/dev/null
"$SR" run --change "$CH" --final >/dev/null; rc=$?
check "AC-6 a final pass right after a not-proven round carries the findings; verdict not OK" '[ "$rc" != 0 ] && [ "$(carried 3)" = 1 ] && ! "$SR" verdict --change "$CH" >/dev/null'
fpround "$TMP/fp6" ""
out_json '[]'; "$SR" run --change "$CH" >/dev/null; rc=$?
check "AC-6 a round without --since after an open round runs no fix proof" '[ "$rc" = 0 ] && [ "$(proof 2 status)" = None ]'

fpround "$TMP/fp9" "sh {files}"
mkdir -p tests && printf '# shared setup line %s\n' 1 2 3 4 5 6 7 8 > tests/check_a.sh && echo 'grep -q "a + 2" a.py' >> tests/check_a.sh && fix
out_json "$MAJOR"; "$SR" run --change "$CH" --since "$H1" >/dev/null; H2="$(git rev-parse HEAD)"
git mv tests/check_a.sh tests/check_b.sh && sed -i.bak 's/a + 2/a + 3/' tests/check_b.sh && rm tests/check_b.sh.bak
printf 'def helper_fn(a):\n    return a + 3\n' > a.py && git add -A && git commit -qm "move test"
out_json '[]'; "$SR" run --change "$CH" --since "$H2" >/dev/null
check "final-pass fix: a test the fix renamed and edited is collected for the proof" '[ "$(proof 2 status)" = proven ] && [ "$(proof 3 status)" = proven ] && proof 3 tests | grep -q check_b.sh'

# 061 hand-over: a finding whose file is gone at HEAD (renamed or deleted) is carried in every later round,
# in warn and block: the reviewer cannot re-report it on the old path, so silence would close it.
for mode in block warn; do for kind in rename rename-edit delete; do
  fpround "$TMP/gone-$mode-$kind" "sh {files}" "$mode"
  mkdir -p tests && echo 'grep -q "a + 2" a.py' > tests/check_fix.sh && fix
  case $kind in
    rename) git mv a.py c.py ;;
    rename-edit) git mv a.py c.py && printf '# moved\n' >> c.py && git add c.py ;;
    delete) git rm -q a.py ;;
  esac
  git commit -qm "$kind"
  out_json '[]'; "$SR" run --change "$CH" --since "$H1" >/dev/null; rc=$?
  H2="$(git rev-parse HEAD)"; echo '# later' >> b.py && git commit -qam later
  "$SR" run --change "$CH" --since "$H2" >/dev/null; rc3=$?
  check "fix proof $mode: $kind of the finding's file carries it in two later rounds (file renamed or deleted)" '[ "$rc" = 1 ] && [ "$rc3" != 0 ] && [ "$(field "$RD/round-2.json" "d[\"findings\"][0][\"carried\"]")|$(field "$RD/round-3.json" "\",\".join(f[\"carried\"] for f in d[\"findings\"])")" = "file renamed or deleted|file renamed or deleted" ]'
done; done

# review.fix_proof: warn (default) | block | off. Unknown values are refused.
fpround "$TMP/fpw1" "" warn
fix; out_json '[]'; out="$("$SR" run --change "$CH" --since "$H1")"; rc=$?
v="$("$SR" verdict --change "$CH")"
check "fix_proof warn, no test_command: the finding closes, and not proven is on the round, the CLI and the verdict" '[ "$rc" = 0 ] && [ "$(carried 2)" = 0 ] && [ "$(proof 2 mode)" = warn ] && proof 2 reason | grep -q test_command && grep -q "fix-proof (warn): not proven: no review.test_command" <<<"$out" && grep -q "fix proof not proven: no review.test_command" <<<"$v"'
fpround "$TMP/fpw2" "sh {files}" warn
fix; out_json '[]'
mcpout="$(python3 -c 'import sys, json; sys.path.insert(0, sys.argv[1]); import server; print(server.call("review_run", {"change": sys.argv[2], "since": sys.argv[3]}))' "$PLUGIN_DIR/mcp" "$CH" "$H1")"
check "fix_proof warn, test_command set but no test: proof runs, finding closes, review_run names not proven" 'python3 - "$mcpout" <<"PY"
import json, sys; r = json.loads(sys.argv[1])
assert r["status"] == "clean", r
assert r["fix_proof"]["status"] == "not_proven" and "no test file" in r["fix_proof"]["reason"], r
assert r["fix_proof_note"].startswith("not proven: no test file"), r
PY'
fpround "$TMP/fpw3" "" off
fix; out_json '[]'; out="$("$SR" run --change "$CH" --since "$H1")"; rc=$?
check "fix_proof off: no proof run, nothing recorded, nothing carried" '[ "$rc" = 0 ] && [ "$(proof 2 status)" = None ] && ! grep -q fix-proof <<<"$out"'
fpround "$TMP/fpw4" ""
perl -pi -e 's/fix_proof: block/fix_proof: maybe/' .specclaw/config.yaml && git commit -qam maybe
fix; out_json '[]'; err="$("$SR" run --change "$CH" --since "$H1" 2>&1)"; rc=$?
check "fix_proof unknown value: refused with an error, no round written, never read as off" '[ "$rc" = 2 ] && grep -q "review.fix_proof must be one of warn, block, off" <<<"$err" && [ ! -f "$RD/round-2.json" ]'
mkrepo "$TMP/fpw5"; out_json "$MAJOR"; "$SR" run --change "$CH" >/dev/null; H1="$(git rev-parse HEAD)"
fix; out_json '[]'; "$SR" run --change "$CH" --since "$H1" >/dev/null; rc=$?
check "fix_proof unset defaults to warn" '[ "$rc" = 0 ] && [ "$(proof 2 mode)" = warn ]'

# After a base-branch merge the proof runs only the change's own tests: a test the merge brought in that
# cannot pass here is not the fix's (it sorts first, so `sh {files}` would run it).
fpround "$TMP/fpm" "sh {files}"
git checkout -q main && mkdir -p tests && echo 'exit 1' > tests/a_main_only.sh && git add -A && git commit -qm "main test" && git checkout -q feat
git merge -q --no-edit main && echo 'grep -q "a + 2" a.py' > tests/check_fix.sh && fix
out_json '[]'; "$SR" run --change "$CH" --since "$H1" >/dev/null; rc=$?
check "fix proof after a base-branch merge runs only the change's own tests" '[ "$rc" = 0 ] && [ "$(proof 2 status)" = proven ] && proof 2 tests | grep -q check_fix.sh && ! proof 2 tests | grep -q a_main_only'

# Tests that cannot run here (no database, no docker) leave the proof not proven, never failed. A run
# recorded elsewhere (`proof`) closes it in the next --since round or the final pass. HAS_DB stands in
# for the missing service.
unset HAS_DB
fpgap() {  # $1 repo; leaves round 2 not proven at the fix commit $F, its CLI output in $out
  fpround "$1" "sh {files}"
  mkdir -p tests && echo 'test -n "${HAS_DB:-}" && grep -q "a + 2" a.py' > tests/check_fix.sh && fix; F="$(git rev-parse HEAD)"
  out_json '[]'; out="$("$SR" run --change "$CH" --since "$H1")"; rc=$?
}
record() { "$SR" proof --change "$CH" --failed-on "$1" --passed-on "$F" --tests "${2:-tests/check_fix.sh}" --command "HAS_DB=1 sh tests/check_fix.sh" >/dev/null && git add -A && git commit -qm "recorded proof"; }
fpgap "$TMP/fpg1"
check "fix proof: tests that cannot run here are not proven, carried, and the CLI says how to record a run elsewhere" '[ "$rc" = 1 ] && [ "$(proof 2 status)" = not_proven ] && [ "$(carried 2)" = 1 ] && grep -q "proof --change .* --failed-on $H1 --passed-on $F --tests tests/check_fix.sh" <<<"$out"'
record "$H1"
"$SR" run --change "$CH" --since "$F" >/dev/null; rc=$?
check "fix proof: a recorded run closes the not-proven fix in the next --since round" '[ "$rc" = 0 ] && [ "$(proof 3 status)" = proven ] && proof 3 reason | grep -q "^recorded run elsewhere" && proof 3 here | grep -q "fail on HEAD" && [ "$(carried 3)" = 0 ]'
"$SR" run --change "$CH" --final >/dev/null
check "fix proof: then the final pass is clean and the verdict OK" '"$SR" verdict --change "$CH" >/dev/null'
fpgap "$TMP/fpg2"; record "$H1"
"$SR" run --change "$CH" --final >/dev/null; rc=$?
check "fix proof: a final pass right after a not-proven round accepts a recorded run" '[ "$rc" = 0 ] && [ "$(proof 3 status)" = proven ] && "$SR" verdict --change "$CH" >/dev/null'
fpgap "$TMP/fpg3"; record "$H1"
echo '# later' >> b.py && git commit -qam "code after the recorded run"
"$SR" run --change "$CH" --since "$F" >/dev/null
check "fix proof: a recorded run followed by a code change is stale and not accepted" '[ "$(proof 3 status)" = not_proven ] && [ "$(carried 3)" = 1 ]'
fpgap "$TMP/fpg4"; record "$(git merge-base main HEAD)"; record "$H1" tests/other.sh
"$SR" run --change "$CH" --since "$F" >/dev/null
check "fix proof: a recorded run from another pre-fix commit, or of other tests, is not accepted" '[ "$(proof 3 status)" = not_proven ] && [ "$(carried 3)" = 1 ]'
check "proof refuses an option for a commit, a fix not after the pre-fix commit, and an empty command" '! "$SR" proof --change "$CH" --failed-on=--output=x --passed-on "$F" --tests t --command c 2>/dev/null && ! "$SR" proof --change "$CH" --failed-on "$F" --passed-on "$H1" --tests t --command c 2>/dev/null && ! "$SR" proof --change "$CH" --failed-on "$H1" --passed-on "$F" --tests t --command " " 2>/dev/null && [ ! -e --output=x ]'
fpround "$TMP/fpg6" "sh {files}"
fix; F="$(git rev-parse HEAD)"; out_json '[]'; out="$("$SR" run --change "$CH" --since "$H1")"; record "$H1"
"$SR" run --change "$CH" --since "$F" >/dev/null
check "fix proof: a fix that changed no test is not proven by a recorded run, and the CLI gives no hint" '[ "$(proof 3 status)" = not_proven ] && proof 3 reason | grep -q "no test file" && [ "$(carried 3)" = 1 ] && ! grep -q "record it" <<<"$out"'
fpround "$TMP/fpg5" "sh {files}"
mkdir -p tests && echo 'exit 0' > tests/check_fix.sh && fix; F="$(git rev-parse HEAD)"
out_json '[]'; "$SR" run --change "$CH" --since "$H1" >/dev/null; record "$H1"
"$SR" run --change "$CH" --since "$F" >/dev/null
check "fix proof: a recorded run never overrides tests that ran here and pass on the pre-fix commit" '[ "$(proof 3 status)" = failed ] && [ "$(carried 3)" = 1 ] && grep -q "fix proof failed: the changed tests pass on" <<<"$("$SR" verdict --change "$CH")"'

# 081: a measured repeat run proves a timing fix one run cannot. A timing test passes on a quiet machine, so
# one run at the pre-fix commit passes and the proof fails; N runs under a stated load, recorded elsewhere,
# show the rate before (at least one failure) and after (none). 'exit 0' stands in for the flaky test.
fpflaky() {  # $1 repo; round 2's test passes on the pre-fix commit here: proof failed at the fix $F
  # The flaky test is on main at the fork point (mkrepo commits what $1 holds); NEW_TEST=1: the fix adds it
  [ -n "${NEW_TEST:-}" ] || { mkdir -p "$1/tests" && echo 'exit 0 # a fixed sleep' > "$1/tests/check_fix.sh"; }
  fpround "$1" "sh {files}"
  mkdir -p tests && echo 'exit 0' > tests/check_fix.sh && fix; F="$(git rev-parse HEAD)"; MB="$(git merge-base main HEAD)"
  out_json '[]'; "$SR" run --change "$CH" --since "$H1" >/dev/null
}
mrec() {  # a measured record through the CLI; R, B, A override runs and failures before and after
  "$SR" proof --change "$CH" --failed-on "$MB" --passed-on "$F" --tests tests/check_fix.sh --command "sh tests/check_fix.sh" \
    --runs "${R:-50}" --load "48 CPU hogs" --failures-before "${B:-8}" --failures-after "${A:-0}" "$@"
}
MUT=(--mutation "drop the fake clock" --mutation-failures 50)  # the fix changed the test: a mutation is required
mline() {  # a hand-written measured record: a good one with $1 (a python dict; None drops a key) applied, committed
  python3 - "$RD/proof.jsonl" "$MB" "$F" "$1" <<'PY'
import json, sys
p, mb, f, upd = sys.argv[1:]
e = {"failed_on": mb, "passed_on": f, "tests": ["tests/check_fix.sh"], "commands": ["sh tests/check_fix.sh"],
     "runs": 50, "load": "48 CPU hogs", "failures_before": 8, "failures_after": 0, "ts": 1,
     "mutation": "drop the fake clock", "mutation_failures": 50}
for k, v in eval(upd, {"F": f, "MB": mb}).items():
    e.pop(k) if v is None else e.__setitem__(k, v)
open(p, "a").write(json.dumps(e) + "\n")
PY
  git add -A && git commit -qm "measured record"
}
fpflaky "$TMP/fpm1"
check "081 AC-1 a timing test that passes on the pre-fix commit here fails the single-run proof" '[ "$(proof 2 status)" = failed ] && [ "$MB" != "$H1" ]'
mrec "${MUT[@]}" >/dev/null && git add -A && git commit -qm "measured proof"
"$SR" run --change "$CH" --since "$F" >/dev/null; rc=$?
check "081 AC-1 a measured run, 8/50 on the merge-base and 50/50 on the fix under load, proves the timing fix" '[ "$rc" = 0 ] && [ "$(proof 3 status)" = proven ] && proof 3 reason | grep -q "^measured run" && proof 3 reason | grep -q "8/50" && proof 3 reason | grep -q "50/50" && proof 3 reason | grep -q "48 CPU hogs" && proof 3 here | grep -q "pass on" && [ "$(carried 3)" = 0 ]'
"$SR" run --change "$CH" --final >/dev/null
check "081 AC-1 then the final pass is clean and the verdict OK" '"$SR" verdict --change "$CH" >/dev/null'
fpflaky "$TMP/fpm2"; mrec --mutation "drop the fake clock" --mutation-failures 50 >/dev/null && git add -A && git commit -qm "measured proof"
"$SR" run --change "$CH" --final >/dev/null; rc=$?
check "081 AC-1 a final pass right after the failed round accepts a measured run and names its mutation" '[ "$rc" = 0 ] && [ "$(proof 3 status)" = proven ] && proof 3 reason | grep -qF "mutation: drop the fake clock (50/50 red)" && "$SR" verdict --change "$CH" >/dev/null'
mkdir -p "$TMP/fpm3/tests" && echo 'exit 1' > "$TMP/fpm3/tests/check_fix.sh"
fpgap "$TMP/fpm3"; MB="$(git merge-base main HEAD)"; mrec "${MUT[@]}" >/dev/null && git add -A && git commit -qm "measured proof"
"$SR" run --change "$CH" --since "$F" >/dev/null; rc=$?
check "081 AC-1 a measured run closes a not-proven proof too" '[ "$rc" = 0 ] && [ "$(proof 3 status)" = proven ] && proof 3 reason | grep -q "^measured run"'

fpflaky "$TMP/fpm4"; r=2
while IFS='|' read -r upd why <&3; do
  mline "$upd"; r=$((r + 1))
  "$SR" run --change "$CH" --since "$F" >/dev/null
  check "081 AC-2 a measured record with $upd is rejected: $why" '[ "$(proof $r status)" = failed ] && proof $r reason | grep -qF "; measured proof rejected: " && proof $r reason | grep -qF "$why" && [ "$(carried $r)" = 1 ]'
done 3<<'ROWS'
{"runs": 49}|49 runs, fewer than review.proof_min_runs (50)
{"failures_before": 0}|failures_before is 0, not 1 to 50
{"failures_before": 51}|failures_before is 51, not 1 to 50
{"failures_after": 1}|failures_after is 1: the fix must pass all 50 runs
{"runs": "fifty"}|runs, failures_before and failures_after must be whole numbers
{"failures_after": False}|runs, failures_before and failures_after must be whole numbers
{"failures_before": None}|runs, failures_before and failures_after must be whole numbers
{"load": None}|no load condition stated
{"commands": []}|no commands or tests recorded
{"failed_on": "0" * 40}|is not a commit here
{"tests": ["tests/other.sh"]}|its tests do not include tests/check_fix.sh
{"tests": ["tests/check_fix.sh", "tests/new.sh"]}|has no tests/new.sh: the commit before must already hold the tests
{"failed_on": F}|is not the pre-fix commit
{"mutation": None, "mutation_failures": None}|tests/check_fix.sh changed between failed_on and passed_on: a measured proof then needs --mutation
{"mutation_failures": 49}|the mutation failed 49 of 50 runs
{"mutation_failures": None}|the mutation failed None of 50 runs
{"mutation": " "}|the mutation is empty
ROWS
NEW_TEST=1 fpflaky "$TMP/fpm8"; mline '{}'
"$SR" run --change "$CH" --since "$F" >/dev/null
check "081 AC-2 a measured run on a commit before the test existed (every run fails on the missing file) is rejected" '[ "$(proof 3 status)" = failed ] && proof 3 reason | grep -qF "measured proof rejected: failed_on ${MB:0:10} has no tests/check_fix.sh" && [ "$(carried 3)" = 1 ]'
git rm -q "$RD/proof.jsonl" && git commit -qm "drop the record"; mrec >/dev/null 2>"$TMP/m6"; rc=$?
check "081 AC-4 proof refuses a measured run on a commit before the test existed, exits 2 and writes nothing" '[ "$rc" = 2 ] && grep -qF "has no tests/check_fix.sh" "$TMP/m6" && [ ! -e "$RD/proof.jsonl" ]'

fpflaky "$TMP/fpm5"; mrec "${MUT[@]}" >/dev/null; echo '# later' >> b.py && git add -A && git commit -qm "code after the measured run"
"$SR" run --change "$CH" --since "$F" >/dev/null
check "081 AC-2 a code change after passed_on makes the measured run stale: rejected" '[ "$(proof 3 status)" = failed ] && proof 3 reason | grep -qF "measured proof rejected: passed_on ${F:0:10}" && [ "$(carried 3)" = 1 ]'

fpsame() {  # $1 repo; the fix puts the test back to main's: the same file at failed_on (the fork point) and the fix
  mkdir -p "$1/tests" && echo 'exit 0' > "$1/tests/check_fix.sh"; mkrepo "$1"
  echo 'exit 0 # a fixed sleep' > tests/check_fix.sh && printf '  fix_proof: block\n  test_command: "sh {files}"\n' >> .specclaw/config.yaml
  git add -A && git commit -qm "flaky test, cfg"; out_json "$MAJOR"; "$SR" run --change "$CH" >/dev/null; H1="$(git rev-parse HEAD)"
  echo 'exit 0' > tests/check_fix.sh && fix; F="$(git rev-parse HEAD)"; MB="$(git merge-base main HEAD)"
  out_json '[]'; "$SR" run --change "$CH" --since "$H1" >/dev/null
}
fpsame "$TMP/fpm9"; mrec >/dev/null 2>"$TMP/m10"; rc=$?; git add -A && git commit -qm "measured proof"
"$SR" run --change "$CH" --since "$F" >/dev/null
check "081 AC-8 the same test at failed_on and passed_on needs no mutation" '[ "$rc" = 0 ] && [ "$(proof 2 status)" = failed ] && [ "$(proof 3 status)" = proven ]'

fpflaky "$TMP/fpm6"; mline '{"runs": 10, "failures_before": 2, "mutation_failures": 10}'
printf '  proof_min_runs: x\n' >> .specclaw/config.yaml && git commit -qam minx; r=2
for v in 0 abc; do
  perl -pi -e "s/proof_min_runs: .*/proof_min_runs: $v/" .specclaw/config.yaml && git commit -qam "min $v"; r=$((r + 1))
  "$SR" run --change "$CH" --since "$F" >/dev/null
  check "081 AC-3 review.proof_min_runs: $v rejects the measured run and names the key" '[ "$(proof $r status)" = failed ] && proof $r reason | grep -qF "review.proof_min_runs must be a whole number of at least 1, not '"'"'$v'"'"'"'
done
perl -pi -e 's/proof_min_runs: .*/proof_min_runs: 10/' .specclaw/config.yaml && git commit -qam "min 10"
"$SR" run --change "$CH" --since "$F" >/dev/null; rc=$?
check "081 AC-3 review.proof_min_runs: 10 accepts 10 runs" '[ "$rc" = 0 ] && [ "$(proof 5 status)" = proven ] && proof 5 reason | grep -q "2/10"'

fpflaky "$TMP/fpm7"
R=49 mrec >/dev/null 2>"$TMP/m1"; rc1=$?
B=0 mrec >/dev/null 2>"$TMP/m2"; rc2=$?
A=1 mrec >/dev/null 2>"$TMP/m3"; rc3=$?
"$SR" proof --change "$CH" --failed-on "$MB" --passed-on "$F" --tests tests/check_fix.sh --command c --runs 50 >/dev/null 2>"$TMP/m4"; rc4=$?
"$SR" proof --change "$CH" --failed-on "$MB" --passed-on "$F" --tests tests/check_fix.sh --command c --mutation m >/dev/null 2>"$TMP/m5"; rc5=$?
check "081 AC-4 proof refuses a measured record the gate would reject, says why, exits 2 and writes nothing" '[ "$rc1$rc2$rc3$rc4$rc5" = 22222 ] && grep -qF "49 runs, fewer than review.proof_min_runs (50)" "$TMP/m1" && grep -qF "failures_before is 0" "$TMP/m2" && grep -qF "failures_after is 1" "$TMP/m3" && grep -qF "all four" "$TMP/m4" && grep -qF -- "--mutation" "$TMP/m5" && [ ! -e "$RD/proof.jsonl" ]'
mrec >/dev/null 2>"$TMP/m7"; rc7=$?
mrec --mutation "" --mutation-failures 50 >/dev/null 2>"$TMP/m8"; rc8=$?
mrec --mutation m --mutation-failures 49 >/dev/null 2>"$TMP/m9"; rc9=$?
check "081 AC-8 proof refuses a changed test with no mutation, an empty mutation and one not red every run" '[ "$rc7$rc8$rc9" = 222 ] && grep -qF "changed between failed_on and passed_on" "$TMP/m7" && grep -qF "the mutation is empty" "$TMP/m8" && grep -qF "failed 49 of 50 runs" "$TMP/m9" && [ ! -e "$RD/proof.jsonl" ]'
out="$(mrec "${MUT[@]}")"; rc=$?
check "081 AC-4 a good measured record is written and summarised" '[ "$rc" = 0 ] && grep -q "8/50" <<<"$out" && grep -q "48 CPU hogs" <<<"$out" && tail -1 "$RD/proof.jsonl" | python3 -c "import json,sys; e=json.load(sys.stdin); assert (e[\"runs\"], e[\"failures_before\"], e[\"failures_after\"], e[\"load\"], e[\"mutation\"], e[\"mutation_failures\"]) == (50, 8, 0, \"48 CPU hogs\", \"drop the fake clock\", 50), e"'

# 061 AC-7: promotion threshold — 3 changes by default, review.learn_threshold overrides.
mkrepo "$TMP/lt"
out_json "$MAJOR"; for c in "$CH" 002-b; do mkdir -p ".specclaw/changes/$c"; "$SR" run --change "$c" >/dev/null; done
check "AC-7 a lesson seen in 2 changes is not proposed by default" '"$SR" learn | grep -q "no recurring lessons"'
printf '  learn_threshold: 2\n' >> .specclaw/config.yaml
check "AC-7 learn_threshold: 2 proposes it" '"$SR" learn | grep -q "^- fp "'
git checkout -q -- .specclaw/config.yaml
mkdir -p .specclaw/changes/003-c; "$SR" run --change 003-c >/dev/null
check "AC-7 a lesson seen in 3 changes is proposed" '"$SR" learn | grep -q "seen 3x"'
proposed="$("$SR" learn | grep -m1 "^- fp ")"; fp="$(sed -nE 's/^- fp ([0-9a-f]+).*/\1/p' <<<"$proposed")"
lesson="$(sed -E 's/^- fp [0-9a-f]+ \[[^]]*\] seen [0-9]+x in [^:]*: //' <<<"$proposed")"
"$SR" learn --reject "$fp" --change "$CH" >/dev/null; rc=$?
check "063 AC-6 learn --reject stops proposing the lesson and keeps it for recall" '[ "$rc" = 0 ] && [ -n "$fp" ] && "$SR" learn | grep -q "no recurring lessons" && [ -n "$lesson" ] && "$SR" memory query --files x | grep -qF "$lesson"'
"$SR" learn --reject "$fp" --change "$CH" >/dev/null 2>&1; rc=$?
check "063 AC-6 rejecting a lesson that is not proposed exits 2" '[ "$rc" = 2 ]'

# 061 AC-1/AC-2: recall hook at /specclaw:plan and /specclaw:build.
RECALL="$PLUGIN_DIR/hooks/recall"
mkrepo "$TMP/rc"
mkdir -p .specclaw/changes/010-new .specclaw/changes/archive/009-old src
printf '# Proposal\nRetry the payment export when the bank queue times out.\n\nFiles: `src/pay/export.py`\n' > .specclaw/changes/010-new/proposal.md
printf '{"kind":"lesson","at":"t","category":"pattern","priority":"high","detail":"own older lesson","action":""}\n{"ev":"start","ts":1}\nnot json\n{"kind":"lesson","at":"t","category":"pattern","priority":"high","detail":"own newest lesson","action":""}\n' > .specclaw/changes/010-new/timeline.jsonl
printf '{"kind":"lesson","at":"t","category":"pattern","priority":"low","detail":"bank queue export needs a timeout","action":""}\n{"kind":"lesson","at":"t","category":"pattern","priority":"low","detail":"unrelated lesson","action":""}\n' > .specclaw/changes/archive/009-old/timeline.jsonl
python3 - "$PLUGIN_DIR/lib" "$TMP/rc" <<"PY"
import sys; sys.path.insert(0, sys.argv[1]); import review_core as rc, review_memory as m
c = rc.Config(sys.argv[2])
m.put(c.mem_dir, [{"rule": "B3", "file": "src/pay/export.py", "message": "memory lesson for export", "severity": "major"},
                  {"rule": "B1", "file": "web/ui.ts", "message": "memory lesson elsewhere", "severity": "blocker"}], change="009-old")
PY
hook() { printf '%s' "$1" | python3 "$RECALL"; }
ctx() { hook "$1" | python3 -c 'import json,sys; print(json.load(sys.stdin)["hookSpecificOutput"]["additionalContext"])'; }
p="$(ctx "{\"prompt\":\"/specclaw:plan 010-new\",\"cwd\":\"$TMP/rc/src\",\"hook_event_name\":\"UserPromptSubmit\"}")"
check "AC-1 /specclaw:plan: own lessons newest first, then memory for the change's files, capped at 3, as yes/no checks" 'python3 - "$p" <<"PY"
import sys; t = sys.argv[1]; L = [l for l in t.splitlines() if l.startswith("- ")]
assert len(L) == 3, t
assert "own newest lesson" in L[0] and "own older lesson" in L[1] and "memory lesson for export" in L[2], t
assert all("yes/no" in l for l in L) and "elsewhere" not in t
PY'
printf '  recall_k: 5\n' >> .specclaw/config.yaml
SKILL_EV="{\"tool_name\":\"Skill\",\"tool_input\":{\"skill\":\"specclaw:build\",\"args\":\"010-new\"},\"cwd\":\"$TMP/rc\",\"hook_event_name\":\"PostToolUse\"}"
s="$(ctx "$SKILL_EV")"
check "AC-1 a Skill call of specclaw:build recalls too; a similar lesson of another change follows memory" 'grep -q "bank queue export needs a timeout" <<<"$s" && ! grep -q "unrelated lesson" <<<"$s" && hook "$SKILL_EV" | grep -q "\"hookEventName\": \"PostToolUse\""'
check "AC-1 other prompts and skills print nothing" '[ -z "$(hook "{\"prompt\":\"hello\",\"cwd\":\"$TMP/rc\"}")" ] && [ -z "$(hook "{\"tool_input\":{\"skill\":\"specclaw:verify\",\"args\":\"010-new\"},\"cwd\":\"$TMP/rc\"}")" ] && [ -z "$(hook "not json")" ]'
u="$(ctx "{\"prompt\":\"/specclaw:build 404-none\",\"cwd\":\"$TMP/rc\",\"hook_event_name\":\"UserPromptSubmit\"}")"; urc=$?
check "AC-2 a missing change says recall unavailable, exit 0" '[ "$urc" = 0 ] && grep -q "recall unavailable" <<<"$u"'
mkdir -p .specclaw/changes/012-lean && printf '# Change\nTouches `src/pay/export.py`.\n' > .specclaw/changes/012-lean/change.md
check "AC-1 a lean change (change.md only) recalls memory for the files it names" 'ctx "{\"prompt\":\"/specclaw:build 012-lean\",\"cwd\":\"$TMP/rc\"}" | grep -q "memory lesson for export"'
mkdir -p .specclaw/changes/011-empty
check "AC-2 no lessons is said, not silent" 'ctx "{\"prompt\":\"/specclaw:plan 011-empty\",\"cwd\":\"$TMP/rc\"}" | grep -q "no past lessons"'
mkdir -p .specclaw/changes/012-locked && mkdir .specclaw/changes/012-locked/timeline.jsonl
check "final-pass fix: an unreadable timeline says recall unavailable, never no past lessons" 'ctx "{\"prompt\":\"/specclaw:plan 012-locked\",\"cwd\":\"$TMP/rc\"}" | grep -q "recall unavailable"'
check "AC-8 hooks.json registers recall on UserPromptSubmit and PostToolUse(Skill)" 'python3 - "$PLUGIN_DIR/hooks/hooks.json" <<"PY"
import json, sys; h = json.load(open(sys.argv[1]))["hooks"]
assert "hooks/recall" in h["UserPromptSubmit"][0]["hooks"][0]["command"]
assert [x for x in h["PostToolUse"] if x["matcher"] == "Skill" and "hooks/recall" in x["hooks"][0]["command"]]
PY'
check "AC-8 the rulebook carries B11 and B12" '"$SR" rules 2>/dev/null | grep -q "B11 " && "$SR" rules 2>/dev/null | grep -q "B12 "'

# 064 AC-1: verdict --head binds the clean verdict to one exact SHA (no records-only drift).
mkrepo "$TMP/h1"
out_json '[]'; "$SR" run --change "$CH" --final >/dev/null
fh="$(git rev-parse HEAD)"
o="$("$SR" verdict --change "$CH" --head "$fh")"; rc=$?
check "064 AC-1 --head at the final-pass SHA exits 0 and prints the final round file" '[ "$rc" = 0 ] && [ "$(sed -n 2p <<<"$o")" = "$RD/round-1.json" ]'
check "064 AC-1 --head at another SHA exits 1" '! "$SR" verdict --change "$CH" --head "$(git rev-parse HEAD~1)" >/dev/null'
git add .specclaw && git commit -qm records
check "064 AC-1 .specclaw-only commits after the final pass: --head at the new HEAD exits 0" '"$SR" verdict --change "$CH" --head "$(git rev-parse HEAD)" >/dev/null'
check "064 AC-1 a prefix of the head SHA is refused" '! "$SR" verdict --change "$CH" --head "$(git rev-parse --short=10 HEAD)" >/dev/null'
o="$("$SR" verdict --change "$CH" --head="--output=$TMP/pwned" 2>&1)"; rc=$?
check "064 AC-1 an option-looking head reaches the gate and is refused as not a full commit id" '[ "$rc" = 1 ] && grep -q "not a full commit id" <<<"$o" && [ ! -e "$TMP/pwned" ]'
check "064 AC-1 an uppercase SHA is refused" '! "$SR" verdict --change "$CH" --head "$(git rev-parse HEAD | tr a-f A-F)" >/dev/null'
rec_head="$(git rev-parse HEAD)"
echo "doc" > NOTES.md && git add NOTES.md && git commit -qm docs
check "064 AC-1 a docs commit outside .specclaw: plain verdict OK, --head exits 1" '"$SR" verdict --change "$CH" >/dev/null && ! "$SR" verdict --change "$CH" --head "$(git rev-parse HEAD)" >/dev/null'
git reset -q --hard "$rec_head"
mkdir -p .specclaw/a/b && echo r > .specclaw/a/b/deep.md && echo r > ".specclaw/é.md" && git add .specclaw && git commit -qm nested
check "064 AC-1 nested and non-ASCII .specclaw paths are records: --head exits 0" '"$SR" verdict --change "$CH" --head "$(git rev-parse HEAD)" >/dev/null'
git reset -q --hard "$rec_head"
git mv b.py .specclaw/b.py && git commit -qm move-into-records
check "064 AC-1 code moved into .specclaw/ is seen leaving its path: --head exits 1" '! "$SR" verdict --change "$CH" --head "$(git rev-parse HEAD)" >/dev/null'
git reset -q --hard "$rec_head"
echo "x = 2" >> b.py && echo r > .specclaw/r.md && git add -A && git commit -qm mixed
check "064 AC-1 a commit touching one code file and one .specclaw file: --head exits 1" '! "$SR" verdict --change "$CH" --head "$(git rev-parse HEAD)" >/dev/null'
git reset -q --hard "$rec_head"
out_json "$MAJOR"; "$SR" run --change "$CH" --final >/dev/null
check "064 AC-1 an open final pass at the given SHA exits 1" '! "$SR" verdict --change "$CH" --head "$(git rev-parse HEAD)" >/dev/null'

# 064 AC-4: finding class is normalised; follow-ups carry it.
check "064 AC-4 class normalised: Data Loss -> data-loss, missing/unknown -> other" 'python3 - "$PLUGIN_DIR/lib" <<"PY"
import sys; sys.path.insert(0, sys.argv[1]); import review_core as rc
class C(rc.Config):
    def __init__(self): self.review = {}
f = rc.calibrate(C(), [{"severity": "minor", "rule": "B1", "file": "x.py", "line": 1, "message": "a", "class": "Data Loss"},
                       {"severity": "minor", "rule": "B2", "file": "y.py", "line": 1, "message": "b"},
                       {"severity": "minor", "rule": "B3", "file": "z.py", "line": 1, "message": "c", "class": "style"},
                       {"severity": "minor", "rule": "B4", "file": "w.py", "line": 1, "message": "d", "class": "SECURITY"}])
assert [x["class"] for x in f] == ["data-loss", "other", "other", "security"], [x["class"] for x in f]
C.release_gate = {"block_on": ["Data Loss", "'law'"]}
assert C().block_on == ["data-loss", "law"], C().block_on
C.release_gate = {"block_on": ["securty"]}
try:
    C().block_on; raise AssertionError("a misspelt gate class must be refused, not ignored")
except rc.ReviewError:
    pass
C.release_gate = {}
assert C().block_on == ["law", "security", "data-loss"]
PY'
mkrepo "$TMP/c4"
out_json '[{"severity":"minor","rule":"B10","file":"a.py","line":1,"message":"naming","class":"law","in_delta":true}]'
"$SR" run --change "$CH" >/dev/null
check "064 AC-4 the follow-up line carries class:" 'grep -q "class:law -->" ".specclaw/changes/$CH/follow-ups.md"'

# 064 AC-5: fast track — one final round, only gate-class blockers block, the rest goes to debt.md once.
ftcfg() { printf 'presets: []\ngit:\n  base_branch: main\nreview:\n  backend: "cat %s.out.json"\n  fast_track: %s\n%s' "$(git rev-parse --show-toplevel)" "$1" "${2:-}" > .specclaw/config.yaml; }
mkrepo "$TMP/ft"
ftcfg all
FT='[{"severity":"major","rule":"S1","file":"a.py","line":2,"message":"token logged","scenario":"s","class":"security","in_delta":true},
 {"severity":"blocker","rule":"B2","file":"a.py","line":1,"message":"crash on none","scenario":"s","class":"other","in_delta":true},
 {"severity":"minor","rule":"B10","file":"a.py","line":1,"message":"naming","in_delta":true}]'
out_json "$FT"; "$SR" run --change "$CH" >/dev/null; rc=$?
check "064 AC-5 fast track: non-gate findings exit 0, round is final, all three land in debt.md" '[ "$rc" = 0 ] && [ "$(field "$RD/round-1.json" "d[\"final\"]")" = True ] && [ "$(grep -c "^- \[ \]" .specclaw/debt.md)" = 3 ] && grep -q "class:security -->" .specclaw/debt.md'
check "064 AC-5 fast track: nothing goes to follow-ups.md; verdict is clean" '[ ! -f ".specclaw/changes/$CH/follow-ups.md" ] && "$SR" verdict --change "$CH" >/dev/null'
"$SR" run --change "$CH" >/dev/null
check "064 AC-5 a re-run does not duplicate debt lines" '[ "$(grep -c "^- \[ \]" .specclaw/debt.md)" = 3 ]'
out_json '[{"severity":"blocker","rule":"S2","file":"a.py","line":2,"message":"sql injection","scenario":"s","class":"security","in_delta":true}]'
"$SR" run --change "$CH" >/dev/null; rc=$?
check "064 AC-5 fast track: a security blocker exits 1 and is not written to debt" '[ "$rc" = 1 ] && ! grep -q "sql injection" .specclaw/debt.md'
ftcfg all "$(printf 'release_gate:\n  block_on: [law]\n')"
"$SR" run --change "$CH" >/dev/null; rc=$?
check "064 AC-5 release_gate.block_on: [law] makes a security blocker debt, not a block" '[ "$rc" = 0 ] && grep -q "sql injection" .specclaw/debt.md'
out_json '[{"severity":"blocker","rule":"B7","file":"a.py","line":2,"message":"unlabelled crash","scenario":"s","in_delta":true}]'
"$SR" run --change "$CH" >/dev/null; rc=$?
check "064 AC-5 fast track: a blocker with no class stays blocking" '[ "$rc" = 1 ] && ! grep -q "unlabelled crash" .specclaw/debt.md'
out_json '[{"severity":"major","rule":"B8","file":"a.py","line":2,"message":"unlabelled major","scenario":"s","in_delta":true}]'
"$SR" run --change "$CH" >/dev/null
check "064 AC-5 an unlabelled major goes to debt as class:unclassified, for the release gate to block" 'grep -q "unlabelled major.*class:unclassified -->" .specclaw/debt.md'
out_json '[{"severity":"major","rule":"S9","file":"a.py","line":2,"message":"leaks\n\n  the token","scenario":"s","class":"security","in_delta":true}]'
"$SR" run --change "$CH" >/dev/null
check "064 AC-5 a multi-line message is one debt line that keeps its class marker" 'grep -q "^- \[ \] \[security major S9\] .*leaks the token .*class:security -->$" .specclaw/debt.md'
sed -i.bak "s/^- \[ \] \(.*leaks the token\)/- [x] \1/" .specclaw/debt.md && rm -f .specclaw/debt.md.bak
"$SR" run --change "$CH" >/dev/null
check "064 AC-5 a ticked item that recurs is listed again as open" '[ "$(grep -c "leaks the token" .specclaw/debt.md)" = 2 ] && grep -q "^- \[ \] .*leaks the token" .specclaw/debt.md'
ftcfg all "$(printf 'release_gate:\n  block_on: [securty]\n')"
"$SR" run --change "$CH" >/dev/null 2>&1; rc=$?
check "064 AC-5 fast track with a misspelt block_on class refuses to run (exit 2)" '[ "$rc" = 2 ]'
mkrepo "$TMP/ft2"
ftcfg "[some-other-change]"
out_json "$FT"; "$SR" run --change "$CH" >/dev/null; rc=$?
check "064 AC-5 fast track off for this change: unchanged loop (exit 1, not final, no debt.md)" '[ "$rc" = 1 ] && [ "$(field "$RD/round-1.json" "d[\"final\"]")" = False ] && [ ! -f .specclaw/debt.md ]'

# 064 AC-7: both CI templates run the verdict and post the status only through the --head gate.
for t in github-actions.yml azure-pipelines.yml; do
  check "064 AC-7 $t: verdict step, status gated by verdict --head, review-loop context" 'f="$PLUGIN_DIR/ci/$t"; grep -q "verdict --change \"\$CHANGE\" --check-head" "$f" && grep -q "if.*verdict --change \"\$CHANGE\" --head \"\$HEAD_SHA\"" "$f" && grep -q "review-loop" "$f"'
done
check "064 AC-7 templates are valid YAML (when PyYAML is installed)" 'python3 -c "import yaml" 2>/dev/null || exit 0; for t in "$PLUGIN_DIR"/ci/*.yml; do python3 -c "import sys,yaml; yaml.safe_load(open(sys.argv[1]))" "$t" || exit 1; done'

# Change 071: git helpers decode UTF-8 (Windows text=True would use cp1252: crash on 0x8f, mojibake on é).
cat > "$TMP/dec.py" <<'PY'
import os, subprocess, sys
sys.path.insert(0, os.path.join(sys.argv[1], "lib"))
import review_core as rc, review_backend as rb
d = os.path.join(sys.argv[2], "café")
os.makedirs(d)
subprocess.run(["git", "-C", d, "init", "-q"], check=True)
with open(os.path.join(d, "f.txt"), "wb") as fh:
    fh.write("café\n".encode() + b"\x8f\n")  # valid UTF-8, then a byte undefined in cp1252 and invalid UTF-8
subprocess.run(["git", "-C", d, "add", "f.txt"], check=True)
diff = rc.git(d, "diff", "--cached")
assert isinstance(diff, str) and "café" in diff and "�" in diff, diff
assert os.path.basename(rc.find_root(d)) == "café"

class Cfg:  # stands in for the loaded config: just what call_backend and _run_tests read
    root = d
    def get(self, k, default=None):  # a backend that echoes stdin, then one raw 0x8f byte
        return {"backend": 'python3 -c "import sys; sys.stdout.buffer.write(sys.stdin.buffer.read() + bytes([143]))"'}.get(k, default)
    def num(self, k, default):
        return default
try:  # the echo is no JSON array, so the reply comes back on the error
    rb.call_backend(Cfg(), "m", "sys", "café 日本")  # U+65E5 is not in cp1252: encoding it raised
    raise AssertionError("an echo parsed as findings")
except rc.ReviewError as e:
    out = e.raw["stdout"]
assert "日本" in out and out.endswith("�"), out
with open(os.path.join(d, "t.py"), "w") as fh:
    fh.write("import sys; sys.stdout.buffer.write(bytes([143]))\n")
subprocess.run(["git", "-C", d, "add", "t.py"], check=True)
subprocess.run(["git", "-C", d, "-c", "user.email=a@b", "-c", "user.name=n", "commit", "-q", "-m", "t"], check=True)
assert rc._run_tests(Cfg(), rc.head(d), ["t.py"], "python3") == (0, None)
PY
check "071 AC-4 git helpers decode non-ASCII diff and repo path as UTF-8 (bad bytes replaced, no crash)" 'python3 "$TMP/dec.py" "$PLUGIN_DIR" "$TMP"'


rules_missing() { local f="$1" id miss=""; shift; for id in "$@"; do grep -q "^- \*\*$id[ *]" "$f" || miss="$miss $id"; done; echo "$miss"; }
sec_ids() { case "$1" in
  base) echo "B13 B14 B15 B16 B17 B18 B19 B20 B21 B22 B23 B24" ;; dotnet) echo "DN7 DN8 DN9 DN10 DN11" ;; python) echo "PY8 PY9 PY10 PY11 PY12 PY13" ;;
  node) echo "ND6 ND7 ND8 ND9 ND10 ND11" ;; nextjs) echo "NX5 NX6 NX7 NX8" ;; react-spa) echo "RS7 RS8 RS9 RS10" ;; esac; }
for pk in base dotnet python node nextjs react-spa; do
  check "Security AC-6 review pack $pk has all its security rules" '[ -z "$(rules_missing "$PLUGIN_DIR/review-rules/$pk.md" $(sec_ids $pk))" ]'
  for id in $(sec_ids $pk); do
    sed "/^- \*\*$id[ *]/d" "$PLUGIN_DIR/review-rules/$pk.md" > "$TMP/pack-mutant.md"
    check "Security AC-7 pack $pk with $id deleted is reported by id" '[ "$(rules_missing "$TMP/pack-mutant.md" $(sec_ids $pk))" = " $id" ]'
  done
done
# 074: review memory in one file per change, combined on read.
mkdir -p "$TMP/pm" && cd "$TMP/pm" && git init -q -b main && echo r > README && git add -A && git commit -qm init
pm_put() { python3 -c 'import sys; sys.path.insert(0, sys.argv[1]); import review_memory as m; m.put(".specclaw/review-memory", [{"rule": "B1", "file": sys.argv[3], "message": sys.argv[3] + " lesson", "severity": "major"}], sys.argv[2])' "$PLUGIN_DIR/lib" "$@"; }
git checkout -qb a main && pm_put 001-a a.py && git add -A && git commit -qm a
git checkout -qb b main && pm_put 002-b b.py && git add -A && git commit -qm b
check "074 AC-1 each branch touches only its own memory file, and the merge is clean" '[ "$(git diff --name-only main a)" = .specclaw/review-memory/001-a.jsonl ] && [ "$(git diff --name-only main b)" = .specclaw/review-memory/002-b.jsonl ] && git checkout -q a && git merge -q --no-edit b >/dev/null 2>&1 && [ "$(python3 -c "import sys; sys.path.insert(0, sys.argv[1]); import review_memory as m; print(len(m.load(sys.argv[2])))" "$PLUGIN_DIR/lib" .specclaw/review-memory)" = 2 ]'
cd "$TMP" || exit 1
cat > "$TMP/combine.py" <<"PY"
import json, os, sys; sys.path.insert(0, sys.argv[1]); import review_memory as m
d = sys.argv[2]; os.makedirs(d)
w = lambda n, *rs: open(os.path.join(d, n), "w").write("".join(json.dumps(r) + "\n" for r in rs))
base = {"fp": "x", "rule": "B1", "lesson": "old", "change": "000-legacy", "status": "ruled"}
w("findings.jsonl", dict(base, count=2, severity="minor", files=["a"], first="2026-01-01", last="2026-02-01"))
w("002-b.jsonl", dict(base, lesson="new", change="002-b", status="active", count=1, severity="major", files=["b"], first="2026-03-01", last="2026-03-01"))
w("003-c.jsonl", dict(base, lesson="new", change="003-c", status="active", count=1, severity="minor", files=["c"], first="2026-04-01", last="2026-04-02"))
[e] = m.load(d)
assert (e["count"], e["severity"], e["files"], e["first"], e["last"]) == (4, "major", ["a", "b", "c"], "2026-01-01", "2026-04-02"), e
assert (e["lesson"], e["change"], e["status"], "marked" in e) == ("old", "000-legacy", "ruled", False), e
legacy = open(os.path.join(d, "findings.jsonl"), "rb").read()
m.mark(d, {"x"}, "rejected", key="learn", change="006-f")
assert sorted(os.listdir(d)) == ["002-b.jsonl", "003-c.jsonl", "006-f.jsonl", "findings.jsonl"], os.listdir(d)
[e] = m.load(d)
assert (e["learn"], e["status"], e["count"]) == ("rejected", "ruled", 4), e
w("004-d.jsonl", dict(base, status="active", marked={"status": "1.0"}, count=1, first="2026-05-01"))
assert m.load(d)[0]["status"] == "active"
w("005-e.jsonl", dict(base, status="retired", marked={"status": "0.5"}, count=1, first="2026-05-01"))
assert m.load(d)[0]["status"] == "active"
m.mark(d, {"x"}, "retired", change="006-f")
assert m.load(d)[0]["status"] == "retired" and open(os.path.join(d, "findings.jsonl"), "rb").read() == legacy
m.put(d, [{"rule": "B1", "file": "z", "message": "m", "fp": "x"}], "006-f")
assert m.load(d)[0]["count"] == 7 and m.load(d)[0]["status"] == "retired", m.load(d)
assert m.compact(d, d, change="002-b")["after"] == 0 and m.load(d) == [], m.load(d)
PY
check "074 AC-2/AC-4 combine: sum count, worst severity, file union, dates, earliest record, newest mark wins" 'python3 "$TMP/combine.py" "$PLUGIN_DIR/lib" "$TMP/cm"'
mkdir -p "$TMP/mut"
for mu in 'count=sum(/count=max(' 'max(marks,/min(marks,'; do
  rm -rf "$TMP/mut/"* "$TMP/cmu" && sed "s/$mu/" "$PLUGIN_DIR/lib/review_memory.py" > "$TMP/mut/review_memory.py"
  check "074 AC-6 the combine test catches the mutant $mu" 'grep -qF "${mu%/*}" "$PLUGIN_DIR/lib/review_memory.py" && ! python3 "$TMP/combine.py" "$TMP/mut" "$TMP/cmu" 2>/dev/null'
done
# AC-12: compact caps the store, not each file, and writes only its change's file: each dropped fp becomes a
# count-0 tombstone there, and load skips a tombstoned fp (round 11 B1 a73057b7948d, round 12 B1; coordinator).
cat > "$TMP/cap.py" <<"PY"
import json, os, sys; sys.path.insert(0, sys.argv[1]); import review_memory as m
d = sys.argv[2]; os.makedirs(d)
w = lambda n, *rs: open(os.path.join(d, n), "w").write("".join(json.dumps(r) + "\n" for r in rs))
rec = lambda fp, sev, **k: dict({"fp": fp, "rule": "B1", "severity": sev, "lesson": fp, "files": [], "count": 1,
                                 "first": "2026-01-01", "last": "2026-01-01", "status": "active"}, **k)
w("001-a.jsonl", rec("a1", "blocker"), rec("a2", "minor"))
w("002-b.jsonl", rec("b1", "major"), rec("b2", "minor"))
w("003-c.jsonl", rec("c1", "blocker"), rec("c2", "major"))
others = lambda: {n: open(os.path.join(d, n), "rb").read() for n in os.listdir(d) if n != "001-a.jsonl"}
before = others()
r = m.compact(d, d, max_entries=4, change="001-a")
assert others() == before, "compact wrote a file other than its change's"
assert sorted(e["fp"] for e in m.load(d)) == ["a1", "b1", "c1", "c2"], m.load(d)
assert (r["before"], r["after"]) == (6, 4), r
PY
cat > "$TMP/retired.py" <<"PY"
import json, os, sys; sys.path.insert(0, sys.argv[1]); import review_memory as m
d = sys.argv[2]; os.makedirs(d)
w = lambda n, *rs: open(os.path.join(d, n), "w").write("".join(json.dumps(r) + "\n" for r in rs))
rec = lambda fp, **k: dict({"fp": fp, "rule": "B1", "severity": "major", "lesson": fp, "files": [], "count": 1,
                            "first": "2026-01-01", "last": "2026-01-01", "status": "active"}, **k)
w("findings.jsonl", rec("L", status="retired"), rec("k"))
w("001-a.jsonl", rec("a"))
w("002-b.jsonl", rec("r", status="retired"), rec("b"))
w("003-c.jsonl", rec("r"), rec("c"))
others = lambda: {n: open(os.path.join(d, n), "rb").read() for n in os.listdir(d) if n != "001-a.jsonl"}
before = others()
m.compact(d, d, change="001-a")
assert others() == before, "compact wrote a file other than its change's"
assert sorted(e["fp"] for e in m.load(d)) == ["a", "b", "c", "k"], m.load(d)
PY
# One rule (round 14, coordinator): a record with no stamp (put or mark) newer than its fp's newest tombstone is
# absent. A re-record after a drop starts fresh at count 1 wherever it lands, a mark after a drop takes effect
# wherever it lands, and load shows no internal stamps.
cat > "$TMP/tomb.py" <<"PY"
import json, os, shutil, sys, time; sys.path.insert(0, sys.argv[1]); import review_memory as m
base = sys.argv[2]; d0 = os.path.join(base, "start"); os.makedirs(d0)
w = lambda n, *rs: open(os.path.join(d0, n), "w").write("".join(json.dumps(r) + "\n" for r in rs))
rec = lambda fp, sev, **k: dict({"fp": fp, "rule": "B1", "severity": sev, "lesson": fp, "files": [], "count": 1,
                                 "first": "2026-01-01", "last": "2026-01-01", "status": "active"}, **k)
w("001-a.jsonl", rec("a1", "blocker"))
w("002-b.jsonl", rec("x", "minor", count=3, files=["old.py"], status="ruled"))
w("003-c.jsonl", rec("x", "minor", count=2, files=["old2.py"]))
m.compact(d0, d0, max_entries=1, change="001-a")
x = lambda d: [e for e in m.load(d) if e["fp"] == "x"]
clean = lambda d: all(not {"seen", "dropped", "marked"} & set(e) for e in m.load(d))
assert x(d0) == [], "the cap did not drop x"
today = time.strftime("%Y-%m-%d")
want = {"fp": "x", "rule": "B1", "severity": "minor", "lesson": "x", "files": ["new.py"], "count": 1,
        "first": today, "last": today, "status": "active"}
def copy(name):
    d = os.path.join(base, name); shutil.copytree(d0, d); return d
def reput(d, change):
    m.put(d, [{"fp": "x", "rule": "B1", "severity": "minor", "file": "new.py", "message": "x"}], change=change)
if sys.argv[3] == "again":   # the dropping change's file, a file with a pre-drop record, a new file
    for change in ("001-a", "002-b", "004-d"):
        d = copy(change); reput(d, change)
        got = [{k: v for k, v in e.items() if k != "change"} for e in x(d)]
        assert got == [want] and clean(d), (change, x(d), m.load(d))
else:                        # learn --reject / --apply marks after a drop and a re-put in 002-b
    for change in ("001-a", "002-b", "003-c", "004-d"):
        for key, val in (("learn", "rejected"), ("status", "ruled")):
            d = copy(change + key); reput(d, "002-b")
            assert m.mark(d, ["x"], val, key=key, change=change) == 1
            got = x(d)
            assert len(got) == 1 and got[0].get(key) == val and got[0]["count"] == 1, (change, key, got)
            assert got[0]["files"] == ["new.py"] and clean(d), (change, key, m.load(d))
PY
check "074 AC-12 a re-record after a drop starts fresh at count 1 in the dropping file, another change's file and a new file" 'python3 "$TMP/tomb.py" "$PLUGIN_DIR/lib" "$TMP/ag" again'
check "074 AC-12 learn --reject/--apply marks after a drop take effect wherever they land; load shows no internal stamps" 'python3 "$TMP/tomb.py" "$PLUGIN_DIR/lib" "$TMP/mk" marks'
for mu in 'mark stamps do not count|s/ + list(r.get("marked", {}).values())//' 'put bumps a pre-tombstone record in place|s/_fresh(own, fp, _cut(groups.get(fp, ())))/_fresh(own, fp, "")/'; do
  rm -rf "$TMP/mut/"* "$TMP/ag" "$TMP/mk" && sed "${mu#*|}" "$PLUGIN_DIR/lib/review_memory.py" > "$TMP/mut/review_memory.py"
  check "074 AC-12 the tombstone tests catch the mutant: ${mu%%|*}" '! cmp -s "$PLUGIN_DIR/lib/review_memory.py" "$TMP/mut/review_memory.py" && ! { python3 "$TMP/tomb.py" "$TMP/mut" "$TMP/ag" again && python3 "$TMP/tomb.py" "$TMP/mut" "$TMP/mk" marks; } 2>/dev/null'
done
check "074 AC-12 compact caps the store through load and leaves every other file byte-identical" 'python3 "$TMP/cap.py" "$PLUGIN_DIR/lib" "$TMP/cap"'
check "074 AC-12 a retired lesson held in two files (or the legacy file) is gone from load; no other file is written" 'python3 "$TMP/retired.py" "$PLUGIN_DIR/lib" "$TMP/ret"'
for mu in 'if cut else/if 0 else' '_write(path, list(own.values()))/_write(path, list(own.values())); _write(os.path.join(mem_dir, LEGACY), [])'; do
  rm -rf "$TMP/mut/"* "$TMP/cap" "$TMP/ret" && sed "s/$mu/" "$PLUGIN_DIR/lib/review_memory.py" > "$TMP/mut/review_memory.py"
  check "074 AC-12 the compact tests catch the mutant ${mu#*/}" '! cmp -s "$PLUGIN_DIR/lib/review_memory.py" "$TMP/mut/review_memory.py" && ! { python3 "$TMP/cap.py" "$TMP/mut" "$TMP/cap" && python3 "$TMP/retired.py" "$TMP/mut" "$TMP/ret"; } 2>/dev/null'
done
check "074 AC-12 a failed write leaves no temp file and the change's file unchanged" 'python3 - "$PLUGIN_DIR/lib" "$TMP/fc" <<"PY"
import json, os, sys; sys.path.insert(0, sys.argv[1]); import review_memory as m
d = sys.argv[2]; os.makedirs(d)
p = os.path.join(d, "001-a.jsonl")
open(p, "w").write(json.dumps({"fp": "r", "rule": "B1", "severity": "major", "lesson": "r", "files": [], "count": 1,
                               "first": "2026-01-01", "last": "2026-01-01", "status": "retired"}) + "\n")
before = open(p, "rb").read()
def fail(*a):
    raise OSError("disk full")
real, m.os.replace = m.os.replace, fail
try:
    m.compact(d, d, change="001-a"); raise SystemExit("no error")
except OSError:
    pass
finally:
    m.os.replace = real
assert open(p, "rb").read() == before and os.listdir(d) == ["001-a.jsonl"], os.listdir(d)
PY'
check "074 AC-3 a legacy findings.jsonl loads exactly as stored, and a put never writes it" 'python3 - "$PLUGIN_DIR/lib" "$TMP/lg" <<"PY"
import json, os, sys; sys.path.insert(0, sys.argv[1]); import review_memory as m
d = sys.argv[2]; os.makedirs(d)
recs = [{"fp": "f%d" % i, "rule": "B%d" % i, "severity": s, "lesson": "lesson %d" % i, "files": ["src/f%d.py" % i],
         "count": i + 1, "first": "2026-01-0%d" % (i + 1), "last": "2026-02-0%d" % (i + 1), "status": st, "change": "00%d-x" % i}
        for i, (s, st) in enumerate([("major", "active"), ("blocker", "ruled"), ("minor", "active")])]
recs[2]["learn"] = "rejected"
p = os.path.join(d, "findings.jsonl"); open(p, "w").write("".join(json.dumps(r) + "\n" for r in recs))
before = open(p, "rb").read()
assert m.load(d) == recs, m.load(d)
assert m.query(d, ["src/f0.py"]).splitlines()[0] == "- [major B0] lesson 0 (files: src/f0.py; seen 1x)"
r = m.put(d, [{"rule": "B0", "file": "src/f0.py", "message": "lesson 0", "severity": "major", "fp": "f0"}], "009-z")
assert r == {"added": 0, "bumped": 1, "total": 3} and open(p, "rb").read() == before, r
assert m.load(d)[0]["count"] == 2 and m.load(d)[1:] == recs[1:]
for bad in ("a/b", "a\\b", "..", "findings", "Findings"):
    try:
        m.put(d, [{"rule": "B1", "file": "a", "message": "m"}], bad); raise SystemExit("accepted " + bad)
    except ValueError:
        pass
PY'
mkdir -p "$TMP/mc/.specclaw/changes/001-x" && cd "$TMP/mc" && git init -q
printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"memory_put","arguments":{"findings":[{"rule":"B1","file":"a.py","message":"m"}],"change":"001-x"}}}' | python3 "$PLUGIN_DIR/mcp/server.py" >/dev/null
check "074 AC-5 MCP memory_put writes only the change's file" '[ "$(ls .specclaw/review-memory)" = 001-x.jsonl ] && [ -s .specclaw/review-memory/001-x.jsonl ]'
check "074 CLI memory compact names the one file it compacted" '"$SR" memory compact --change 001-x | grep -qx "memory 001-x.jsonl: 1 -> 1 entries"'
cp .specclaw/review-memory/001-x.jsonl "$TMP/repo-before"
check "074 compact with no change is refused (CLI, MCP, library) and touches no file" '! "$SR" memory compact >/dev/null 2>"$TMP/cerr" && grep -q "needs a change" "$TMP/cerr" && ! grep -q Traceback "$TMP/cerr" && printf "%s\n" "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"memory_compact\",\"arguments\":{}}}" | python3 "$PLUGIN_DIR/mcp/server.py" | grep -q "\"isError\": true" && ! python3 -c "import sys; sys.path.insert(0, sys.argv[1]); import review_memory as m; m.compact(sys.argv[2], sys.argv[2])" "$PLUGIN_DIR/lib" .specclaw/review-memory 2>/dev/null && cmp -s .specclaw/review-memory/001-x.jsonl "$TMP/repo-before"'
check "074 an unreadable memory file raises in put, mark and compact and is never rewritten" 'python3 - "$PLUGIN_DIR/lib" "$TMP/ur" <<"PY"
import os, sys; sys.path.insert(0, sys.argv[1]); import review_memory as m
d = sys.argv[2]
for name, call in [("001-x", lambda: m.put(d, [{"rule": "B1", "file": "a", "message": "m"}], "001-x")),
                   ("003-z", lambda: m.mark(d, {"f"}, "ruled", change="003-z")), ("002-y", lambda: m.compact(d, d, change="002-y"))]:
    os.makedirs(os.path.join(d, name + ".jsonl"))   # a path that exists but cannot be read as a file
    try:
        call(); raise SystemExit("no error for " + name)
    except OSError as e:
        assert not isinstance(e, FileNotFoundError), e
    assert os.path.isdir(os.path.join(d, name + ".jsonl")) and not os.path.exists(os.path.join(d, name + ".jsonl.tmp"))
    os.rmdir(os.path.join(d, name + ".jsonl"))
PY'
check "074 AC-7 the guard denies a per-change memory file" 'deny "{\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":\"/p/.specclaw/review-memory/001-x.jsonl\"}}"'
check "074 AC-10 every library writer needs a change, _repo is never written, and a legacy _repo.jsonl is still read" 'python3 - "$PLUGIN_DIR/lib" "$TMP/nc" <<"PY"
import json, os, sys; sys.path.insert(0, sys.argv[1]); import review_memory as m
d = sys.argv[2]; os.makedirs(d)
p = os.path.join(d, "_repo.jsonl")
open(p, "w").write(json.dumps({"fp": "r", "rule": "B1", "severity": "minor", "lesson": "old", "files": ["a"], "count": 1,
                               "first": "2026-01-01", "last": "2026-01-01", "status": "active", "change": ""}) + "\n")
before = open(p, "rb").read()
assert [e["fp"] for e in m.load(d)] == ["r"], m.load(d)
item = [{"rule": "B1", "file": "a", "message": "m"}]
for ch in ("", "_repo", "_REPO"):
    for call in (lambda: m.put(d, item, ch), lambda: m.mark(d, {"r"}, "ruled", change=ch), lambda: m.compact(d, d, change=ch)):
        try:
            call(); raise SystemExit("accepted change %r" % ch)
        except ValueError:
            pass
assert sorted(os.listdir(d)) == ["_repo.jsonl"] and open(p, "rb").read() == before, os.listdir(d)
assert m.mark(d, {"nope"}, "ruled", change="009-new") == 0 and sorted(os.listdir(d)) == ["_repo.jsonl"], os.listdir(d)
PY'
mkdir -p "$TMP/ln/.specclaw/changes/"{001-a,002-b,003-c,004-d,005-e} && cd "$TMP/ln" && git init -q -b main
python3 -c 'import sys; sys.path.insert(0, sys.argv[1]); import review_memory as m
for c in ("001-a", "002-b", "003-c"):
    m.put(".specclaw/review-memory", [{"rule": "B1", "file": "a.py", "message": "lesson one", "severity": "major"},
                                      {"rule": "B2", "file": "b.py", "message": "lesson two", "severity": "major"}], c)' "$PLUGIN_DIR/lib"
git add -A && git commit -qm init
fp1="$("$SR" learn | sed -nE 's/^- fp ([0-9a-f]+).*/\1/p' | sed -n 1p)"; fp2="$("$SR" learn | sed -nE 's/^- fp ([0-9a-f]+).*/\1/p' | sed -n 2p)"
mcp_put() { printf '%s\n' "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"memory_put\",\"arguments\":{\"findings\":[{\"rule\":\"B1\",\"file\":\"a.py\",\"message\":\"m\"}]$1}}}" | python3 "$PLUGIN_DIR/mcp/server.py"; }
check "074 AC-10 learn --apply/--reject and MCP memory_put with no change are refused with a message and write nothing" '[ -n "$fp1" ] && [ -n "$fp2" ] && ! "$SR" learn --reject "$fp1" 2>"$TMP/le1" && ! "$SR" learn --apply "$fp2" 2>"$TMP/le2" && grep -q -- "--change" "$TMP/le1" && grep -q -- "--change" "$TMP/le2" && ! grep -q Traceback "$TMP/le1" "$TMP/le2" && mcp_put "" | grep -q "\"isError\": true" && [ -z "$(git status --porcelain)" ]'
check "074 AC-11 compact and learn naming a missing or misspelt change are refused and create no file" '! "$SR" memory compact --change 004-dd 2>"$TMP/le3" && grep -q "no memory file" "$TMP/le3" && ! "$SR" learn --reject "$fp1" --change 004-dd 2>"$TMP/le4" && grep -q "no change folder" "$TMP/le4" && ! "$SR" learn --apply "$fp2" --change 004-dd 2>/dev/null && mcp_put ",\"change\":\"004-dd\"" | grep -q "\"isError\": true" && ! grep -q Traceback "$TMP/le3" "$TMP/le4" && [ -z "$(git status --porcelain)" ]'
git checkout -qb a main && "$SR" learn --reject "$fp1" --change 004-d >/dev/null && git add -A && git commit -qm a
git checkout -qb b main && "$SR" learn --apply "$fp2" --change 005-e >/dev/null && git add -A && git commit -qm b
check "074 AC-10 learn on two branches for two changes touches only each change's file and merges cleanly" '[ "$(git diff --name-only main a)" = .specclaw/review-memory/004-d.jsonl ] && [ "$(git diff --name-only main b -- "*.jsonl")" = .specclaw/review-memory/005-e.jsonl ] && git checkout -q a && git merge -q --no-edit b >/dev/null 2>&1 && "$SR" learn | grep -q "no recurring lessons" && [ -z "$(git status --porcelain)" ]'
# 082 AC-1: verdict exits as run does: 3 not run (or no rounds), 4 escalated, 1 open.
cfg82() { printf 'presets: []\ngit:\n  base_branch: main\nreview:\n  backend: "%s"\n' "$1" > .specclaw/config.yaml; }
mkrepo "$TMP/v82"
"$SR" verdict --change "$CH" >/dev/null; v0=$?
out_json "$MAJOR"; "$SR" run --change "$CH" >/dev/null; "$SR" verdict --change "$CH" >/dev/null; v1=$?
"$SR" run --change "$CH" >/dev/null; "$SR" run --change "$CH" >/dev/null; rr=$?; "$SR" verdict --change "$CH" >/dev/null; v4=$?
cfg82 false; "$SR" run --change "$CH" >/dev/null 2>&1; "$SR" verdict --change "$CH" >/dev/null; v3=$?
"$SR" verdict --change "$CH" --head "$(git rev-parse HEAD)" >/dev/null; vh=$?
check "082 AC-1 verdict exits 3 with no rounds, 1 open, 4 escalated, 3 not run, 3 not run with --head" '[ "$rr" = 4 ] && [ "$v0 $v1 $v4 $v3 $vh" = "3 1 4 3 3" ]'

# 082 AC-2: the backend command is resolved on PATH before it is spawned (Windows: npx is npx.CMD).
mkrepo "$TMP/w82"
cfg82 "no-such-backend-082 -p"; err="$("$SR" run --change "$CH" 2>&1)"; rc=$?
check "082 AC-2 a backend command not on PATH exits 3 and names it" '[ "$rc" = 3 ] && grep -q "backend command not found on PATH: no-such-backend-082" <<<"$err"'
check "082 AC-2 call_backend spawns the path shutil.which resolves, with no shell" 'python3 - "$PLUGIN_DIR/lib" <<"PY"
import sys, types; sys.path.insert(0, sys.argv[1]); import review_core as rc, review_backend as rb
class C(rc.Config):
    def __init__(self): self.review = {"backend": "npx -y x"}; self.root = "."
seen = []
rb.shutil.which = lambda c: "/resolved/" + c + ".CMD"
def run(argv, **kw):
    seen.append((argv, kw.get("shell")))
    return types.SimpleNamespace(returncode=0, stdout="[]", stderr="")
rb.subprocess.run = run
assert rb.call_backend(C(), "m", "s", "p") == [] and seen == [(["/resolved/npx.CMD", "-y", "x"], None)], seen
PY'
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*)
    mkdir -p "$TMP/cmdbin" && printf '@echo []\r\n' > "$TMP/cmdbin/fakebk082.cmd"
    cfg82 "fakebk082 -p"; PATH="$TMP/cmdbin:$PATH" "$SR" run --change "$CH" >/dev/null 2>&1; rc=$?
    check "082 AC-2 a backend that is only a .cmd on PATH runs (Windows)" '[ "$rc" = 0 ]' ;;
esac
mkrepo "$TMP/r82"
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) bk=bk82.cmd; printf '@echo []\r\n' > $bk ;;
  *) bk=bk82.sh; printf '#!/bin/sh\necho []\n' > $bk; chmod +x $bk ;;
esac
cfg82 "./$bk"; mkdir -p sub && cd sub && "$SR" run --change "$CH" >/dev/null 2>&1; rc=$?; cd ..
check "082 AC-2 a relative backend path resolves against the repo root, run from a subfolder" '[ "$rc" = 0 ]'

# 082 AC-3: an unusable backend reply is kept, redacted, beside the round record.
mkrepo "$TMP/k82"
TOK82="sk-ant-api03-$(printf 'Q%.0s' $(seq 1 30))"
reply_ok() {  # <round file> <expected exit> <text in stdout+stderr>: the kept reply holds all four keys, no token
  python3 - "$1" "$2" "$3" "$TOK82" <<"PY"
import json, sys
rnd, code, text, tok = sys.argv[1:]
path = json.load(open(rnd)).get("raw_reply")
assert path, "no raw_reply in the round file"
raw = open(path, encoding="utf-8").read()
d = json.loads(raw)
assert set(d) == {"backend", "exit", "stdout", "stderr"} and d["exit"] == int(code), d
assert text in d["stdout"] + d["stderr"] and "sk-ant-<redacted>" in raw and tok not in raw, d
assert tok not in open(rnd).read()
print(path)
PY
}
cfg82 "echo looks fine $TOK82"; err="$("$SR" run --change "$CH" 2>&1)"; rc=$?
k1="$(reply_ok "$RD/round-1.json" 0 "looks fine")"
check "082 AC-3 no JSON array: exit 3, reply kept (backend, exit, stdout, stderr; token redacted), path printed" '[ "$rc" = 3 ] && [ -n "$k1" ] && grep -qF "backend reply kept: $k1" <<<"$err" && ! grep -qF "$TOK82" <<<"$err"'
cfg82 "sh -c 'echo oops $TOK82 >&2; exit 5'"; err="$("$SR" run --change "$CH" 2>&1)"; rc=$?
k2="$(reply_ok "$RD/round-2.json" 5 "oops")"
check "082 AC-3 a backend exiting non-zero: exit 3, reply kept, the error tail redacted" '[ "$rc" = 3 ] && [ -n "$k2" ] && grep -qF "backend reply kept: $k2" <<<"$err" && grep -q "backend exited 5" <<<"$err" && ! grep -qF "$TOK82" <<<"$err"'

cd "$TMP" || exit 1
echo
[ "$FAILS" -eq 0 ] && echo "All specclaw-review tests passed." || echo "$FAILS failure(s)."
exit $((FAILS > 0))
