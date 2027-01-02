#!/usr/bin/env bash
# version-above-base.sh (change 085): when anything under plugins/ differs between HEAD and its merge-base
# with the base branch (origin/$BASE_REF when BASE_REF is set, as CI sets it to the PR's target; else
# lib/base-ref.sh base_merge_base: git.base_branch, else origin/HEAD, else main), the
# synced plugin version at HEAD must be strictly above the merge-base's. Nothing under plugins/ changed
# passes: main's own push build after a merge, where the merge-base is HEAD. CI runs it next to the
# version-sync step, which keeps every manifest equal to this one.
# Exit 0 pass, 1 not bumped, 2 not checked (no base ref, no merge-base, or an unreadable version).
set -uo pipefail

root="$(git rev-parse --show-toplevel)" || exit 2
# shellcheck source=../lib/base-ref.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/base-ref.sh"
if [ -n "${BASE_REF:-}" ]; then
  # CI passes the PR's target branch; a target that is not fetched is never replaced by another base.
  ref="origin/$(printf '%s\n' "$BASE_REF" | base_branch_name)"
  if ! git -C "$root" rev-parse --verify --quiet "${ref}^{commit}" >/dev/null; then
    echo "::error::version check: not checked, base ref ${ref} not found (BASE_REF=${BASE_REF}); fetch it (fetch-depth: 0)"
    exit 2
  fi
  mb="$(git -C "$root" merge-base "$ref" HEAD 2>/dev/null)" || mb=-
else
  read -r mb ref <<<"$(base_merge_base "$root")"
fi
if [ -z "${mb:-}" ] || [ "$mb" = - ]; then
  echo "::error::version check: not checked, no merge-base with the base branch (${ref:-no base ref}); fetch it (fetch-depth: 0)"
  exit 2
fi
if git -C "$root" diff --quiet "$mb" HEAD -- plugins/; then
  echo "version check: nothing under plugins/ changed since ${mb:0:10} (${ref})"
  exit 0
fi
ver() { git -C "$root" show "$1:plugins/specclaw/.claude-plugin/plugin.json" | python3 -c 'import json, sys; print(json.load(sys.stdin)["version"])'; }
old="$(ver "$mb")" && new="$(ver HEAD)" || { echo "::error::version check: not checked, cannot read the version"; exit 2; }
python3 - "$old" "$new" <<'PY'
import sys
def parse(v):
    try:
        return tuple(int(p) for p in v.split("."))
    except ValueError:
        print(f"::error::version check: not checked, cannot parse version '{v}' (dotted numbers only)")
        sys.exit(2)
old, new = (parse(v) for v in sys.argv[1:])
sys.exit(0 if new > old else 1)
PY
case $? in
  0) echo "version check: ${new} is above ${old} at the merge-base with ${ref}" ;;
  1) echo "::error::version check: plugins/ changed but version ${new} is not above ${old} at the merge-base with ${ref}; bump every manifest to the next patch"; exit 1 ;;
  *) exit 2 ;;  # not checked: the parse named the bad value
esac
