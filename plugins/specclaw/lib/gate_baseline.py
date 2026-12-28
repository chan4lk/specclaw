#!/usr/bin/env python3
"""gate_baseline — the one reader and writer of .specclaw/gate-baseline.json (change 076).

specclaw-preset-check imports it; specclaw-quality-scan runs it:
    gate_baseline.py apply|write <tool> <root>   (violations as a JSON array on stdin)
apply prints {file, new, baselined, stale}; write replaces <tool>'s entries. Exit 2 on a baseline
that cannot be trusted, which is never read as "everything allowed".

An entry is {tool, rule, file, symbol, count}: tool + rule + file + symbol is the key, so a
violation that moves to other lines keeps its key; count is how many violations share it.
"""
import json, os, sys
from collections import Counter

PATH = ".specclaw/gate-baseline.json"
TOOLS = ("preset-check", "quality-scan")
FIELDS = ("tool", "rule", "file", "symbol", "count")


class BaselineError(Exception):
    pass


def default_symbol(v):
    return v.get("symbol", "")


def load(root):
    """None when there is no baseline file, else a Counter of (tool, rule, file, symbol)."""
    p = os.path.join(root, PATH)
    if not os.path.lexists(p):
        return None
    try:
        with open(p, encoding="utf-8") as fh:
            doc = json.load(fh)
    except (OSError, ValueError) as e:
        raise BaselineError(f"{PATH} cannot be read as JSON: {e}")
    if not isinstance(doc, dict) or doc.get("version") != 1 or not isinstance(doc.get("entries"), list):
        raise BaselineError(f'{PATH} must be {{"version": 1, "entries": [...]}}')
    base = Counter()
    for i, e in enumerate(doc["entries"]):
        if not (isinstance(e, dict) and sorted(e) == sorted(FIELDS) and e["tool"] in TOOLS
                and all(isinstance(e[k], str) for k in FIELDS[1:4]) and e["rule"] and e["file"]
                and type(e["count"]) is int and e["count"] > 0):
            raise BaselineError(f"{PATH} entry {i} is malformed: it needs {', '.join(FIELDS)} "
                                f"(tool one of {', '.join(TOOLS)}, count above 0)")
        key = tuple(e[k] for k in FIELDS[:4])
        if key in base:
            raise BaselineError(f"{PATH} entry {i} repeats the key of an earlier entry")
        base[key] = e["count"]
    return base


def split(tool, violations, base, symbol=default_symbol):
    """The first `count` violations of a key are baselined, the rest new; unmatched entries are stale."""
    seen, new, held = Counter(), [], []
    for v in violations:
        key = (tool, v["rule"], v["file"], symbol(v))
        seen[key] += 1
        (held if seen[key] <= base[key] else new).append(v)
    stale = [dict(zip(FIELDS, key + (n - seen[key],)))
             for key, n in sorted(base.items()) if key[0] == tool and n > seen[key]]
    return {"file": PATH, "new": new, "baselined": held, "stale": stale}


def write(root, tool, violations, symbol=default_symbol):
    """Replace tool's entries with the current violations; refuse a baseline load() cannot trust."""
    base = load(root) or Counter()
    current = Counter((tool, v["rule"], v["file"], symbol(v)) for v in violations)
    keep = {k: n for k, n in base.items() if k[0] != tool}
    rows = [json.dumps(dict(zip(FIELDS, k + (n,)))) for k, n in sorted({**keep, **current}.items())]
    p = os.path.join(root, PATH)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p + ".tmp", "w", encoding="utf-8", newline="\n") as fh:
        fh.write('{"version": 1, "entries": [\n' + "".join(f"  {r},\n" for r in rows).rstrip(",\n")
                 + ("\n" if rows else "") + "]}\n")
    os.replace(p + ".tmp", p)
    print(f"gate baseline: {sum(current.values())} {tool} violation(s) recorded in {PATH}", file=sys.stderr)


def main(argv):
    if len(argv) != 3 or argv[0] not in ("apply", "write") or argv[1] not in TOOLS:
        print(f"usage: gate_baseline.py apply|write <{'|'.join(TOOLS)}> <root> < violations.json", file=sys.stderr)
        return 2
    verb, tool, root = argv
    violations = json.load(sys.stdin)
    try:
        if verb == "write":
            write(root, tool, violations)
            return 0
        print(json.dumps(split(tool, violations, load(root) or Counter())))
        return 0
    except BaselineError as e:
        print(f"gate baseline: {e}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
