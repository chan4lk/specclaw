# shellcheck shell=bash
# lib/base-ref.sh — the merge-base with the base branch, shared by hooks/done-guard and
# specclaw-verify size (change 060), and a split part's declared base (change 083). Sourced, never
# executed: no top-level side effects.

# base_branch_name (a filter): a branch name from a configured base or a remote ref. One leading
# refs/remotes/origin/, origin/ or refs/heads/ is dropped, never another segment: batch/x and feature/x/y stay
# whole (change 085). The same rule is baseBranchName in hooks/core/base.ts and branch_name in
# specclaw-review's review_drift.py.
base_branch_name() { sed -E 's#^(refs/remotes/origin/|origin/|refs/heads/)##'; }

# base_config_branch <config.yaml>
# git.base_branch by the same rules as hooks/core/base.ts (baseBranchFrom); both are tested against
# tests/fixtures/base-branch.tsv. The git: block runs until a column-0 line that is not blank and not a
# comment; any indent; a comment needs a space before its # (as yaml_val); one pair of quotes dropped.
base_config_branch() {
  # CRLF configs: \r is stripped first, as in baseBranchFrom.
  tr -d '\r' 2>/dev/null <"$1" | awk '/^[^[:space:]#]/ { g = ($0 ~ /^git:/); next }
       g && /^[[:space:]]+base_branch:/ { sub(/^[[:space:]]+base_branch:/, ""); print; exit }' \
    | sed -E 's/[[:space:]]+#.*$//; s/^[[:space:]]+//; s/[[:space:]]+$//; s/^"(.*)"$/\1/'"; s/^'(.*)'$/\\1/" | base_branch_name || true
}

# base_merge_base <root>
# The base is git.base_branch, else origin/HEAD, else main; origin/<base> is preferred over a
# local <base>, as in specclaw-check-staged. No network (no gh). Prints "<merge-base sha> <ref>",
# "- <ref>" when the ref exists but has no merge-base with HEAD (a shallow clone), or nothing when
# there is no base ref.
base_merge_base() {
  local root="$1" base ref sha
  base="$(base_config_branch "$root/.specclaw/config.yaml")"
  [ -n "$base" ] || base="$(git -C "$root" symbolic-ref --quiet refs/remotes/origin/HEAD 2>/dev/null | base_branch_name || true)"
  [ -n "$base" ] || base=main
  for ref in "origin/$base" "$base"; do
    if git -C "$root" rev-parse --verify --quiet "$ref" >/dev/null 2>&1; then
      sha="$(git -C "$root" merge-base "$ref" HEAD 2>/dev/null)" || sha=-
      printf '%s %s\n' "$sha" "$ref"
      return 0
    fi
  done
}

# split_base <root> <change_dir>
# A sequential split part declares its base, the previous part's head, at column 0 of its tasks.md (or
# the lean change.md): 'Split: part <k> of <N>, base <ref>'. Prints "<sha> <ref> <k> <N>", nothing when
# there is no Split line, or the reason with exit 2: a fault in it is "could not count", never the base branch.
split_base() {
  local root="$1" dir="$2" line sha ref k n
  local re='^([-*][[:space:]]+)?\**[Ss]plit(\**:|:\**)\**[[:space:]]*part ([0-9]+) of ([0-9]+), base ([^[:space:]]+)[[:space:]]*$'
  line="$(grep -hE '^([-*][[:space:]]+)?\**[Ss]plit(\**:|:\**)' "$dir/tasks.md" "$dir/change.md" 2>/dev/null | tr -d '\r' || true)"
  [ -n "$line" ] || return 0
  [ "$(wc -l <<<"$line")" -eq 1 ] || { echo "more than one Split line in $dir"; return 2; }
  [[ "$line" =~ $re ]] && k=$((10#${BASH_REMATCH[3]})) n=$((10#${BASH_REMATCH[4]})) ref="${BASH_REMATCH[5]}" &&
    [ "$k" -ge 1 ] && [ "$k" -le "$n" ] ||
    { echo "the Split line must read 'Split: part <k> of <N>, base <ref>' with k from 1 to N, got '$line'"; return 2; }
  sha="$(git -C "$root" rev-parse --verify --quiet --end-of-options "${ref}^{commit}")" ||
    { echo "split base $ref does not resolve to a commit"; return 2; }
  git -C "$root" merge-base --is-ancestor "$sha" HEAD 2>/dev/null || { echo "split base $ref is not an ancestor of HEAD"; return 2; }
  printf '%s %s %s %s\n' "$sha" "$ref" "$k" "$n"
}
