// git.base_branch from .specclaw/config.yaml, by the same rules as lib/base-ref.sh (base_config_branch);
// tests/fixtures/base-branch.tsv holds the cases both are tested against.
// The `git:` block runs until a column-0 line that is not blank and not a comment; the key may have any
// indent; a comment needs a space before its `#` (as yaml_val); one pair of surrounding quotes is dropped.
const GIT_BLOCK = /^git:[^\n]*\n((?:[ \t]*\n|[ \t]+[^\n]*\n?|#[^\n]*\n?)*)/m
const KEY = /^[ \t]+base_branch:([^\n]*)$/m

// One leading remote or heads prefix, never another segment: batch/x and feature/x/y stay whole (change 085).
// The same rule is base_branch_name in lib/base-ref.sh and branch_name in specclaw-review's review_drift.py.
export function baseBranchName(ref: string): string {
  return ref.replace(/^(?:refs\/remotes\/origin\/|origin\/|refs\/heads\/)/, '')
}

export function baseBranchFrom(config: string): string {
  const lf = config.replace(/\r/g, '') // CRLF configs: the same \r strip as base_config_branch
  const value = KEY.exec(GIT_BLOCK.exec(lf)?.[1] ?? '')?.[1] ?? ''
  return baseBranchName(value.replace(/[ \t]+#.*$/, '').trim().replace(/^"(.*)"$/, '$1').replace(/^'(.*)'$/, '$1'))
}
