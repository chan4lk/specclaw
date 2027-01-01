# review_backend.py — one call to the review backend (change 082, moved out of review_core.py).
#
# Resolves the backend command on PATH before spawning it, and keeps a reply it cannot use, redacted,
# for the round to write beside its record.
import json
import os
import re
import shutil
import subprocess
import tempfile

import review_core as rc

# The fleet tracker's redaction (specclaw-fleet/image/tracker.sh `redact`), the same three patterns.
SECRETS = [(re.compile(r"sk-ant-[A-Za-z0-9_-]+"), "sk-ant-<redacted>"),
           (re.compile(r"eyJ[A-Za-z0-9._-]{20,}"), "<jwt-redacted>"),
           (re.compile(r"[A-Za-z0-9+/_-]{40,}"), "<redacted>")]


def redact(text):
    for pat, sub in SECRETS:
        text = pat.sub(sub, text)
    return text


def call_backend(cfg, model, system, prompt):
    """The findings of one pass. ReviewError code 3 when it cannot run or its reply is unusable (`.raw`: the reply)."""
    with tempfile.NamedTemporaryFile("w", suffix=".md", delete=False, encoding="utf-8") as fh:
        fh.write(system)
        sysfile = fh.name
    argv, inline = rc.backend_argv(cfg, model, sysfile)
    if inline:
        prompt = system + "\n\n" + prompt
    try:
        # CreateProcess launches a bare name only as a .exe: npx is npx.CMD on Windows (WinError 2).
        # A path resolves against the repo root, where the backend runs; a bare name on PATH.
        name = argv[0]
        exe = shutil.which(name if os.path.basename(name) == name else os.path.join(cfg.root, name))
        if not exe:
            raise rc.ReviewError(f"backend command not found on PATH: {argv[0]}", 3)
        # Managed plugins' hooks ignore --settings; SPECCLAW_NESTED tells specclaw's own hooks to stand down.
        r = subprocess.run([exe, *argv[1:]], input=prompt, capture_output=True, text=True, cwd=cfg.root,
                           env={**os.environ, "SPECCLAW_NESTED": "review"},
                           encoding="utf-8", errors="replace", timeout=cfg.num("timeout_seconds", 900))
    except (OSError, subprocess.TimeoutExpired) as e:
        raise rc.ReviewError(f"backend did not run: {e}", 3)
    finally:
        os.unlink(sysfile)
    raw = {"backend": argv[0], "exit": r.returncode, "stdout": r.stdout, "stderr": r.stderr}
    if r.returncode != 0:
        tail = redact((r.stderr or r.stdout).strip())[-400:]   # redacted whole: a cut token still matches
        raise rc.ReviewError(f"backend exited {r.returncode}: {tail}", 3, raw)
    try:
        return rc.parse_findings(r.stdout)
    except rc.ReviewError as e:
        e.raw = raw
        raise


def save_reply(cdir, n, raw):
    """Write an unusable reply, every string redacted, as review/round-<n>-reply.json; its path."""
    path = os.path.join(cdir, "review", f"round-{n}-reply.json")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as fh:
        json.dump({k: redact(v) if isinstance(v, str) else v for k, v in raw.items()}, fh, indent=1)
    return path
