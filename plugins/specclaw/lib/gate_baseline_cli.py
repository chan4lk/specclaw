#!/usr/bin/env python3
"""specclaw-quality-scan's entry to gate_baseline (change 076):
    gate_baseline_cli.py apply|write <tool> <root>   (violations as a JSON array on stdin)
apply prints {file, new, baselined, stale}; write replaces <tool>'s entries. Exit 2 on a baseline
that cannot be trusted, which is never read as "everything allowed".
"""
import json, sys
from collections import Counter

sys.dont_write_bytecode = True
import gate_baseline as gb  # noqa: E402


def main(argv):
    if len(argv) != 3 or argv[0] not in ("apply", "write") or argv[1] not in gb.TOOLS:
        print(f"usage: gate_baseline_cli.py apply|write <{'|'.join(gb.TOOLS)}> <root> < violations.json",
              file=sys.stderr)
        return 2
    verb, tool, root = argv
    violations = json.load(sys.stdin)
    try:
        if verb == "write":
            gb.write(root, tool, violations)
            return 0
        print(json.dumps(gb.split(tool, violations, gb.load(root) or Counter())))
        return 0
    except gb.BaselineError as e:
        print(f"gate baseline: {e}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
