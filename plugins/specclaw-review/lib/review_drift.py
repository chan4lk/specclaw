# review_drift.py — the base branch (change 085), and does a final pass still cover a later commit (change 084);
# both moved out of review_core.py.
#
# Only records may follow a final pass, with one exemption that fails closed: merges of the base branch that
# leave the branch's own diff as it was (records and plugin-manifest version lines aside).
import re
import subprocess

import review_core as rc

MANIFEST_DIRS = (".claude-plugin", ".codex-plugin")
VERSION_LINE = re.compile(r'\s*"version"\s*:\s*"[^"\\]*"\s*,?\s*')   # the whole line, nothing else on it


# One leading remote or heads prefix, never another segment: batch/x and feature/x/y stay whole. The same rule
# is base_branch_name in plugins/specclaw/lib/base-ref.sh and baseBranchName in hooks/core/base.ts.
BRANCH_PREFIX = re.compile(r"^(?:refs/remotes/origin/|origin/|refs/heads/)")


def branch_name(ref):
    return BRANCH_PREFIX.sub("", ref)


def base_ref(cfg):
    """origin/<base>, else <base>: the base is git.base_branch, else origin/HEAD's branch, else main."""
    base = branch_name(cfg.git.get("base_branch") or "")
    if not base:
        head = rc.git(cfg.root, "symbolic-ref", "-q", "refs/remotes/origin/HEAD", check=False).strip()
        base = branch_name(head) or "main"
    for ref in (f"origin/{base}", base):
        if rc.git(cfg.root, "rev-parse", "-q", "--verify", ref + "^{commit}", check=False).strip():
            return ref
    raise rc.ReviewError(f"base branch '{base}' not found (set git.base_branch)")


def final_pass_drift(cfg, fsha, to="HEAD", allowed=None):
    """(still_ok, note) for a final pass that is not `to`: only records-only commits may follow it.

    `allowed(path)` decides what counts as a record; the default is `is_skip` (records, docs, generated).
    """
    allowed = allowed or (lambda f: rc.is_skip(cfg, f))
    if not _ancestor(cfg, fsha, to):
        return False, f" (the final pass is not in {to[:10]}'s history: rebased or shallow; run --final again)"
    # --no-renames: a move lists both paths, so code moved into an allowed path is still seen leaving;
    # -z: raw path bytes, so a non-ASCII record path is not quoted out of its prefix
    later = [f for f in rc.git(cfg.root, "diff", "--name-only", "--no-renames", "-z", f"{fsha}..{to}").split("\0") if f]
    if all(allowed(f) for f in later):
        return True, " (+ records-only commits)"
    try:
        why = _not_base_merge(cfg, fsha, to, allowed)
    except (rc.ReviewError, ValueError, OSError) as e:   # a check that cannot run is drift, never an exemption
        why = f"base-merge check failed: {e}"
    if why:
        return False, f" (code changed after the final pass: {why})"
    return True, " (+ base merge, branch diff unchanged)"


def _ancestor(cfg, a, b):
    return subprocess.run(["git", "-C", cfg.root, "merge-base", "--is-ancestor", a, b], capture_output=True).returncode == 0


def _not_base_merge(cfg, fsha, to, allowed):
    """None when each later first-parent commit is records-only or a merge of the base, and the branch's own
    diff is unchanged; otherwise the reason."""
    base = base_ref(cfg)
    for line in rc.git(cfg.root, "rev-list", "--first-parent", "--parents", f"{fsha}..{to}").splitlines():
        c, *parents = line.split()
        if len(parents) == 1:
            own = rc.git(cfg.root, "diff-tree", "-r", "--root", "--no-commit-id", "--name-only", "--no-renames", "-z", c)
            if not all(allowed(f) for f in own.split("\0") if f):
                return f"{c[:10]} is not records-only"
        elif len(parents) != 2 or not _ancestor(cfg, parents[1], base):
            return f"{c[:10]} is not a merge of {base}"
    if _own_diff(cfg, fsha, base, allowed) != _own_diff(cfg, to, base, allowed):
        return "the branch's own diff changed"
    return None


def _own_diff(cfg, tip, base, allowed):
    """The branch's diff from its one merge-base with `base` to `tip`: {path: (old mode, new mode, old, new)}, where
    old and new are blob ids, or for a plugin manifest its text without version lines.

    Blob ids, not patch ids, on purpose: the diff must stay byte-identical. A base edit to a file the branch also
    changes moves the pre-image, so it is drift even when it merges cleanly: the final pass never saw that file.
    """
    bases = rc.git(cfg.root, "merge-base", "--all", tip, base).split()
    if len(bases) != 1:
        raise rc.ReviewError(f"{tip[:10]} has {len(bases)} merge-bases with {base}")
    parts = rc.git(cfg.root, "diff", "--raw", "-z", "--no-renames", "--no-abbrev", bases[0], tip).split("\0")[:-1]
    if len(parts) % 2 or not all(m.startswith(":") for m in parts[0::2]):
        raise rc.ReviewError("git diff --raw: unexpected output")
    out = {}
    for meta, path in zip(parts[0::2], parts[1::2]):
        old_mode, new_mode, old, new, _status = meta[1:].split(" ")   # ValueError on any other shape
        if allowed(path):
            continue
        folder, _, name = path.rpartition("/")
        if name in ("plugin.json", "marketplace.json") and folder.rpartition("/")[2] in MANIFEST_DIRS:
            old, new = _unversioned(cfg, old), _unversioned(cfg, new)
            if (old_mode, old) == (new_mode, new):
                continue
        out[path] = (old_mode, new_mode, old, new)
    return out


def _unversioned(cfg, blob):
    text = "" if not blob.strip("0") else rc.git(cfg.root, "cat-file", "blob", blob)
    return "\n".join(line for line in text.splitlines() if not VERSION_LINE.fullmatch(line))
