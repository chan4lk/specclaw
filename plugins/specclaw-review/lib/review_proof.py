"""Fix proofs recorded elsewhere: a run (`record_proof`) that closes a proof this machine could not make, and a
measured run (repeat runs under a stated load) that proves a timing fix a single run cannot.

Lines in changes/<c>/review/proof.jsonl; `with_recorded_proof` decides whether one proves a round's fix.
"""
import json
import os
import re
import subprocess
import time

import review_core as rc

# A record holding any of these is measured: all must be present and hold, or the gate says why not.
MEASURED = ("runs", "load", "failures_before", "failures_after")


def _proof_file(cdir):
    return os.path.join(cdir, "review", "proof.jsonl")


def recorded_proofs(cdir):
    """Runs recorded elsewhere (`record_proof`), oldest first; unreadable lines are skipped."""
    try:
        lines = open(_proof_file(cdir), encoding="utf-8").read().splitlines()
    except OSError:
        return []
    out = []
    for ln in lines:
        try:
            e = json.loads(ln)
        except ValueError:
            continue
        if isinstance(e, dict):
            out.append(e)
    return out


def _ancestor(cfg, a, b):
    return subprocess.run(["git", "-C", cfg.root, "merge-base", "--is-ancestor", a, b], capture_output=True).returncode == 0


def _measured_fields(cfg, e):
    """The first reason a measured record's own fields cannot prove a fix, or None."""
    runs, before, after = (e.get(k) for k in ("runs", "failures_before", "failures_after"))
    if not all(type(x) is int for x in (runs, before, after)):   # type(): a JSON true is not a count
        return "runs, failures_before and failures_after must be whole numbers"
    least = str(cfg.get("proof_min_runs", 50)).strip()
    if not re.fullmatch(r"[0-9]+", least) or int(least) < 1:
        return f"review.proof_min_runs must be a whole number of at least 1, not {least!r}"
    if runs < int(least):
        return f"{runs} runs, fewer than review.proof_min_runs ({least})"
    if not 1 <= before <= runs:
        return f"failures_before is {before}, not 1 to {runs}: the pre-fix commit must fail at least once in the runs"
    if after:
        return f"failures_after is {after}: the fix must pass all {runs} runs"
    if not isinstance(e.get("load"), str) or not e["load"].strip():
        return "no load condition stated"
    if not (isinstance(e.get("commands"), list) and e["commands"] and isinstance(e.get("tests"), list) and e["tests"]):
        return "no commands or tests recorded"
    if "mutation" in e or "mutation_failures" in e:
        if not isinstance(e.get("mutation"), str) or not e["mutation"].strip():
            return "the mutation is empty: say what was broken"
        if type(e.get("mutation_failures")) is not int or e["mutation_failures"] != runs:
            return (f"the mutation failed {e.get('mutation_failures')!r} of {runs} runs: the fix's test must fail every "
                    f"run with the guarded code broken")
    return None


def _blob(cfg, sha, path):
    r = subprocess.run(["git", "-C", cfg.root, "rev-parse", "--verify", "-q", f"{sha}:{path}"], capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else None


def _absent_at(cfg, sha, tests):
    """Why a measured run on `sha` proves nothing when a recorded test is not there, or None: every run of a
    missing file fails, on the file, not on the timing."""
    absent = [t for t in tests if _blob(cfg, sha, t) is None]
    return f"failed_on {sha[:10]} has no {', '.join(absent)}: the commit before must already hold the tests" if absent else None


def _unmutated(cfg, pre, fixed, e):
    """Why a measured run proves nothing without a mutation, or None: when a test differs between the two commits,
    the runs before ran the old test, so only a mutation shows the fix's test fails with the guarded code broken."""
    changed = [] if "mutation" in e else [t for t in e["tests"] if _blob(cfg, pre, t) != _blob(cfg, fixed, t)]
    return (f"{', '.join(changed)} changed between failed_on and passed_on: a measured proof then needs --mutation "
            f"and --mutation-failures (the fix's test red every run with the guarded code broken)") if changed else None


def _measured_gap(cfg, e, proof):
    """The first reason a measured record does not prove this round's fix, or None."""
    why = _measured_fields(cfg, e)
    if why:
        return why
    pre, fixed = str(e.get("failed_on")), str(e.get("passed_on"))
    for name, sha in (("failed_on", pre), ("passed_on", fixed)):
        if not re.fullmatch(r"[0-9a-f]{40,64}", sha) or subprocess.run(
                ["git", "-C", cfg.root, "cat-file", "-e", f"{sha}^{{commit}}"], capture_output=True).returncode:
            return f"{name} {sha!r} is not a commit here"
    missing = sorted(set(proof["tests"]) - set(e["tests"]))
    if missing:
        return f"its tests do not include {', '.join(missing)}"
    why = _absent_at(cfg, pre, e["tests"]) or _unmutated(cfg, pre, fixed, e)
    if why:
        return why
    if not _ancestor(cfg, pre, proof["base"]):
        return f"failed_on {pre[:10]} is not the pre-fix commit {proof['base'][:10]} or an ancestor of it"
    if pre == fixed or not _ancestor(cfg, pre, fixed):
        return f"failed_on {pre[:10]} is not an earlier commit of passed_on {fixed[:10]}"
    if not rc._final_pass_drift(cfg, fixed)[0]:
        return f"passed_on {fixed[:10]} is not in HEAD's history with only records after it"
    return None


def record_proof(cfg, change, failed_on, passed_on, tests, commands, measured=None, mutation=None, mutation_failures=None):
    """Record that `tests` failed on `failed_on` and passed on `passed_on`, run elsewhere with `commands`.

    `measured` ({runs, load, failures_before, failures_after}, all or none) makes it a measured run; it is
    refused when the gate would reject its fields. `mutation` says what a mutation check of a measured run broke and
    `mutation_failures` how many of its runs failed."""
    cdir = rc.change_dir(cfg, change)
    pre, fixed = rc.resolve_since(cfg, failed_on, "--failed-on"), rc.resolve_since(cfg, passed_on, "--passed-on")
    tests, commands = [t.strip() for t in tests if t.strip()], [c.strip() for c in commands if c.strip()]
    if not tests or not commands:
        raise rc.ReviewError("--tests and --command must name the test files and the commands that ran")
    if pre == fixed or not _ancestor(cfg, pre, fixed):
        raise rc.ReviewError("--failed-on must be an earlier commit of --passed-on's history (the pre-fix commit, then the fix)")
    e = {"failed_on": pre, "passed_on": fixed, "tests": sorted(set(tests)), "commands": commands, "ts": int(time.time())}
    given = {k: v for k, v in (measured or {}).items() if v is not None}
    if given and set(given) != set(MEASURED):
        raise rc.ReviewError("a measured proof needs all four of --runs, --load, --failures-before and --failures-after")
    mut = {k: v for k, v in (("mutation", mutation), ("mutation_failures", mutation_failures)) if v is not None}
    if mut and not given:
        raise rc.ReviewError("--mutation and --mutation-failures belong to a measured proof (--runs, --load, --failures-before, --failures-after)")
    if given:
        e.update(given, **mut)
        e["load"] = e["load"].strip()
        why = _measured_fields(cfg, e) or _absent_at(cfg, pre, e["tests"]) or _unmutated(cfg, pre, fixed, e)
        if why:
            raise rc.ReviewError(f"measured proof refused: {why}")
    os.makedirs(os.path.dirname(_proof_file(cdir)), exist_ok=True)
    with open(_proof_file(cdir), "a", encoding="utf-8") as fh:
        fh.write(json.dumps(e, sort_keys=True) + "\n")
    return e


def with_recorded_proof(cfg, cdir, proof):
    """A not-proven proof is proven by a run recorded elsewhere of the same tests from the same pre-fix commit
    (`against`) to a fix with only records after it. A failed proof (the tests ran here and pass on the pre-fix
    commit) is overridden only by a measured run that holds (`_measured_gap`): for a timing test one pass there
    is expected. A fix that changed no test is never proven. A rejected measured run is named in the reason."""
    if proof.get("status") not in ("not_proven", "failed") or not proof.get("tests"):
        return proof
    rejected = None
    for e in reversed(recorded_proofs(cdir)):
        fixed = str(e.get("passed_on"))
        if any(k in e for k in MEASURED):
            why = _measured_gap(cfg, e, proof)
            if not why:
                runs = e["runs"]
                return dict(proof, status="proven", here=proof.get("reason", ""), recorded=e,
                            reason=f"measured run elsewhere under {e['load']}: {len(e['tests'])} test file(s) fail "
                                   f"{e['failures_before']}/{runs} on {e['failed_on'][:10]} and pass {runs}/{runs} on "
                                   f"{fixed[:10]} ({'; '.join(e['commands'])})"
                                   + (f"; mutation: {e['mutation']} ({e['mutation_failures']}/{runs} red)" if "mutation" in e else ""))
            rejected = rejected or why
        elif (proof["status"] == "not_proven" and e.get("failed_on") == proof["against"] and e.get("commands")
                and e.get("tests") and set(proof["tests"]) <= set(e["tests"]) and re.fullmatch(r"[0-9a-f]{40,64}", fixed)
                and rc._final_pass_drift(cfg, fixed)[0]):
            return dict(proof, status="proven", here=proof["reason"], recorded=e,
                        reason=f"recorded run elsewhere: {len(e['tests'])} test file(s) fail on {e['failed_on'][:10]} "
                               f"and pass on {e['passed_on'][:10]} ({'; '.join(e['commands'])})")
    if rejected:
        return dict(proof, reason=f"{proof.get('reason', '')}; measured proof rejected: {rejected}")
    return proof
