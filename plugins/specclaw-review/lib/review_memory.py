"""Review memory: a repo-committed, bounded lesson store, one file per change (<change>.jsonl).

One JSON object per line. Every write names a change and touches only its file, so parallel branches never
edit the same file; `load` combines a fingerprint's records. `compact` prunes the whole store by writing tombstones
(a `dropped` stamp) into its change's file only. `put` and `mark` stamp what they write, and a record with no stamp
newer than its fp's newest tombstone is absent everywhere: `load` skips it, `put` and `mark` start it fresh.
findings.jsonl and _repo.jsonl are legacy: read, never written.
Reached only through this module (CLI and MCP server); the PreToolUse hook denies direct reads.
"""
import hashlib
import json
import math
import os
import re
import sys
import time

LEGACY = "findings.jsonl"
SEV_WEIGHT = {"blocker": 3, "major": 2, "minor": 1}


def fingerprint(rule, path, message):
    top = "/".join((path or "").split("/")[:2])
    words = re.findall(r"[a-z0-9_]+", (message or "").lower())[:8]
    key = "|".join([rule or "", top, " ".join(words)])
    return hashlib.sha1(key.encode("utf-8")).hexdigest()[:12]


def _file(mem_dir, change=""):
    """This change's file. Every writer needs a change; findings.jsonl and _repo.jsonl are read, never written."""
    if not change:
        raise ValueError("a memory write needs a change: name the change whose file to write")
    if change in (".", "..") or change.lower() in (LEGACY[:-6], "_repo") or "/" in change or "\\" in change:
        raise ValueError(f"not a change name: {change!r}")
    return os.path.join(mem_dir, change + ".jsonl")


def _names(mem_dir):
    try:
        return [LEGACY] + sorted(n for n in os.listdir(mem_dir) if n.endswith(".jsonl") and n != LEGACY)
    except FileNotFoundError:
        return []


def _read(path):
    """One file's records by fp; the last line wins (a union merge can leave two versions of one record).
    Only a missing file reads as empty: any other failure raises, so a failed read never leads to a rewrite."""
    out = {}
    try:
        fh = open(path, encoding="utf-8")
    except FileNotFoundError:
        return out
    with fh:
        for n, line in enumerate(fh, 1):
            line = line.strip()
            if not line:
                continue
            try:
                entry = json.loads(line)
            except ValueError:
                print(f"specclaw-review: WARN: memory line {n} of {path} is not JSON; skipped", file=sys.stderr)
                continue
            if isinstance(entry, dict) and entry.get("fp"):
                out[entry["fp"]] = entry
    return out


def _combine(recs):
    """One entry from a fingerprint's records across files: summed count, worst severity, file union,
    earliest first, latest last, the earliest record's text; status/learn from the newest mark."""
    real = sorted((r for r in recs if int(r.get("count", 1))), key=lambda r: r.get("first", ""))
    if len(recs) == 1 or not real:
        return (real or [None])[0]   # a lone mark stub (count 0) is no entry
    e = dict(real[0], count=sum(int(r.get("count", 1)) for r in recs), last=max(r.get("last", "") for r in real),
             files=sorted({f for r in real for f in r.get("files", [])}),
             severity=max((r.get("severity") for r in real), key=lambda s: SEV_WEIGHT.get(s, 0)))
    for key, default in (("status", "active"), ("learn", None)):
        # an unstamped non-default value (legacy) is the oldest mark; a fresh "active" is no mark at all
        marks = [r for r in recs if key in r.get("marked", {}) or r.get(key, default) != default]
        if marks:
            e[key] = max(marks, key=lambda r: r.get("marked", {}).get(key, ""))[key]
    e.pop("marked", None)
    return e


def _groups(mem_dir):
    groups = {}
    for name in _names(mem_dir):
        for fp, e in _read(os.path.join(mem_dir, name)).items():
            groups.setdefault(fp, []).append(e)
    return groups


def _cut(rs):
    """A fp's newest tombstone stamp across its records, or ""."""
    return max((r["dropped"] for r in rs if r.get("dropped")), default="")


def _stamp(r):
    """A record's newest put or mark stamp."""
    return max([r.get("seen", "")] + list(r.get("marked", {}).values()))


def _fresh(own, fp, cut):
    """A record of fp with no stamp newer than its newest tombstone is absent: keep only this file's tombstone."""
    r = own.get(fp)
    if cut and r and _stamp(r) <= cut:
        own[fp] = {"fp": fp, "count": 0, **({"dropped": r["dropped"]} if r.get("dropped") else {})}


def _entries(groups):
    out = []
    for rs in groups.values():
        cut = _cut(rs)
        e = _combine([r for r in rs if _stamp(r) > cut] if cut else rs)
        if e:
            out.append({k: v for k, v in e.items() if k not in ("seen", "dropped", "marked")})
    return out


def load(mem_dir):
    return _entries(_groups(mem_dir))


def _write(path, entries):
    """Write a temp file and rename it over `path`; on failure the temp file is removed and `path` is untouched."""
    tmp = path + ".tmp"
    try:
        with open(tmp, "w", encoding="utf-8") as fh:
            for e in entries:
                fh.write(json.dumps(e, sort_keys=True) + "\n")
        os.replace(tmp, path)
    except OSError:
        if os.path.isfile(tmp):
            os.remove(tmp)
        raise


def save(mem_dir, entries, change=""):
    os.makedirs(mem_dir, exist_ok=True)
    _write(_file(mem_dir, change), entries)


def put(mem_dir, items, change=""):
    """Upsert findings into this change's file. A repeat there bumps count/last and merges files."""
    own = _read(_file(mem_dir, change))
    groups = _groups(mem_dir)
    known = {e["fp"] for e in _entries(groups)}
    today = time.strftime("%Y-%m-%d")
    stamp = f"{time.time():.6f}"
    added = bumped = 0
    for it in items:
        fp = it.get("fp") or fingerprint(it.get("rule"), it.get("file"), it.get("message") or it.get("lesson"))
        files = [f for f in [it.get("file")] + list(it.get("files") or []) if f]
        bumped += fp in known
        added += fp not in known
        known.add(fp)
        _fresh(own, fp, _cut(groups.get(fp, ())))
        if fp in own and own[fp].get("count"):
            e = own[fp]
            e["count"] = int(e.get("count", 1)) + 1
            e["last"] = today
            e["seen"] = stamp
            e["files"] = sorted(set(e.get("files", [])) | set(files))
            if SEV_WEIGHT.get(it.get("severity"), 0) > SEV_WEIGHT.get(e.get("severity"), 0):
                e["severity"] = it["severity"]
        else:
            e = {"fp": fp, "rule": it.get("rule", ""), "severity": it.get("severity", "minor"),
                 "lesson": (it.get("lesson") or it.get("message") or "").strip(), "files": sorted(set(files)),
                 "count": 1, "first": today, "last": today, "status": "active", "change": change}
            own[fp] = {**e, **own.get(fp, {}), "count": 1, "seen": stamp}   # keeps a stub's marks and tombstone
    save(mem_dir, list(own.values()), change)
    return {"added": added, "bumped": bumped, "total": len(known)}


def _overlap(e, files):
    """3 a shared file, 2 a shared folder, 1 a shared top folder, 0 none."""
    s = 0
    for f in files:
        d = os.path.dirname(f)
        top = f.split("/")[0]
        for g in e.get("files", []):
            if g == f:
                s = max(s, 3)
            elif d and os.path.dirname(g) == d:
                s = max(s, 2)
            elif g.split("/")[0] == top:
                s = max(s, 1)
    return s


def _score(e, files):
    return _overlap(e, files) + SEV_WEIGHT.get(e.get("severity"), 0) + math.log2(max(1, int(e.get("count", 1))))


def render(e):
    lesson = e.get("lesson", "")
    if len(lesson) > 300:
        lesson = lesson[:297] + "..."
    files = ", ".join(e.get("files", [])[:3])
    return f"- [{e.get('severity')} {e.get('rule')}] {lesson} (files: {files}; seen {e.get('count', 1)}x)"


def query(mem_dir, files, budget=1500, k=10):
    """Top-k active entries for `files`, never exceeding `budget` tokens (chars/4)."""
    active = [e for e in load(mem_dir) if e.get("status") == "active"]
    ranked = sorted(active, key=lambda e: (-_score(e, files), e["fp"]))
    lines, used = [], 0
    for e in ranked[:k]:
        line = render(e)
        cost = (len(line) + 1 + 3) // 4
        if used + cost > budget:
            break
        lines.append(line)
        used += cost
    return "\n".join(lines)


def closest(mem_dir, files, k):
    """The k active entries that share a file, folder or top folder with `files`, in memory_query's order."""
    hits = [e for e in load(mem_dir) if e.get("status") == "active" and _overlap(e, files)]
    return sorted(hits, key=lambda e: (-_score(e, files), e["fp"]))[:k]


def compact(mem_dir, root, decay_days=180, max_entries=2000, change=""):
    """Prune the whole store, writing only this change's file. The retired/stale drop and the max_entries cap
    apply to the combined entries of every file (legacy included); each dropped fp becomes a count-0 tombstone
    in this change's file, which makes every file's older records of that fp absent. A change is required, and its
    file must exist."""
    path = _file(mem_dir, change)
    if not os.path.lexists(path):
        raise ValueError(f"no memory file for change {change!r}: {os.path.basename(path)}")
    own = _read(path)
    entries = load(mem_dir)
    cutoff = time.strftime("%Y-%m-%d", time.localtime(time.time() - decay_days * 86400))
    keep = []
    for e in entries:
        if e.get("status") == "retired":
            continue
        gone = e.get("files") and not any(os.path.exists(os.path.join(root, f)) for f in e["files"])
        if gone and e.get("last", "") < cutoff:
            continue
        keep.append(e)
    keep = sorted(keep, key=lambda e: (-_score(e, []), e["fp"]))[:max_entries]
    drop = {e["fp"] for e in entries} - {e["fp"] for e in keep}
    if drop:
        stamp = f"{time.time():.6f}"
        own.update({fp: {"fp": fp, "count": 0, "dropped": stamp} for fp in drop})
        _write(path, list(own.values()))
    return {"file": os.path.basename(path), "before": len(entries), "after": len(keep)}


def mark(mem_dir, fps, status, key="status", change=""):
    """Mark known fps in this change's file (a count-0 stub for a fp held elsewhere); the newest mark wins.
    No known fp writes nothing."""
    path = _file(mem_dir, change)
    groups = _groups(mem_dir)
    hit = {e["fp"] for e in _entries(groups)} & set(fps)
    if not hit:
        return 0
    own = _read(path)
    stamp = f"{time.time():.6f}"
    for fp in hit:
        _fresh(own, fp, _cut(groups[fp]))
        e = own.setdefault(fp, {"fp": fp, "count": 0})
        e[key] = status
        e.setdefault("marked", {})[key] = stamp
    save(mem_dir, list(own.values()), change)
    return len(hit)
