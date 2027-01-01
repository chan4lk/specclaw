"""gate_baseline — the one reader and writer of .specclaw/gate-baseline.json (change 076).

specclaw-preset-check imports it; specclaw-quality-scan reaches it through gate_baseline_cli.py.
load() raises BaselineError on a baseline that cannot be trusted, never read as "everything allowed".

An entry is {tool, rule, file, symbol, count}: tool + rule + file + symbol is the key, so a
violation that moves to other lines keeps its key; count is how many violations share it.
A file-length entry (change 080) has lines in place of count: the file's length when recorded,
the most it may have while it stays baselined (shrink-only).
"""
import json, os, sys
from collections import Counter

PATH = ".specclaw/gate-baseline.json"
TOOLS = ("preset-check", "quality-scan", "file-length")
KEY = ("tool", "rule", "file", "symbol")


def measure(tool):
    return "lines" if tool == "file-length" else "count"


def row(key, n):
    return dict(zip(KEY + (measure(key[0]),), key + (n,)))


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
        m = measure(e.get("tool")) if isinstance(e, dict) else "count"
        if not (isinstance(e, dict) and e.get("tool") in TOOLS and sorted(e) == sorted(KEY + (m,))
                and all(isinstance(e[k], str) for k in KEY[1:]) and e["rule"] and e["file"]
                and type(e[m]) is int and e[m] > 0):
            raise BaselineError(f"{PATH} entry {i} is malformed: it needs {', '.join(KEY)} and count "
                                f"(lines for file-length) above 0, tool one of {', '.join(TOOLS)}")
        key = tuple(e[k] for k in KEY)
        if key in base:
            raise BaselineError(f"{PATH} entry {i} repeats the key of an earlier entry")
        base[key] = e[m]
    return base


def split(tool, violations, base, symbol=default_symbol):
    """The first `count` violations of a key are baselined, the rest new; unmatched entries are stale.
    A file-length violation is baselined while its lines are at most the entry's; longer, it is new
    with baseline_lines."""
    sized = measure(tool) == "lines"
    seen, new, held = Counter(), [], []
    for v in violations:
        key = (tool, v["rule"], v["file"], symbol(v))
        seen[key] += 1
        if (v["lines"] if sized else seen[key]) <= base[key]:
            held.append(v)
        else:
            new.append({**v, "baseline_lines": base[key]} if sized and key in base else v)
    stale = [row(key, n if sized else n - seen[key]) for key, n in sorted(base.items())
             if key[0] == tool and (not seen[key] if sized else n > seen[key])]
    return {"file": PATH, "new": new, "baselined": held, "stale": stale}


def write(root, tool, violations, symbol=default_symbol):
    """Replace tool's entries with the current violations; refuse a baseline load() cannot trust."""
    base = load(root) or Counter()
    current = Counter()
    for v in violations:
        key = (tool, v["rule"], v["file"], symbol(v))
        current[key] = v["lines"] if measure(tool) == "lines" else current[key] + 1
    keep = {k: n for k, n in base.items() if k[0] != tool}
    rows = [json.dumps(row(k, n)) for k, n in sorted({**keep, **current}.items())]
    p = os.path.join(root, PATH)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p + ".tmp", "w", encoding="utf-8", newline="\n") as fh:
        fh.write('{"version": 1, "entries": [\n' + "".join(f"  {r},\n" for r in rows).rstrip(",\n")
                 + ("\n" if rows else "") + "]}\n")
    os.replace(p + ".tmp", p)
    print(f"gate baseline: {len(violations)} {tool} violation(s) recorded in {PATH}", file=sys.stderr)
