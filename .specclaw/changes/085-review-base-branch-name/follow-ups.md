# Follow-ups

Deferred by the review loop: minors and pre-existing findings.

- [minor B1] `.github/workflows/ci.yml:218` The version-above-base step ignores the PR's target branch. It gets the base from base_merge_base: git.base_branch, else origin/HEAD, else main. actions/checkout does not set origin/HEAD, so without a configured base_branch a PR into a batch/ integration branch is compared against origin/main, not the branch it merges into. The specclaw-review CI already passes `github.base_ref`. Consider passing it here too, for example as an override the script reads, so the check uses the branch the PR actually targets. (round 3) <!-- fp:a61d09265950 class:other -->
- [follow-up] Move the specclaw-check-staged, build, pr, azdo-pr and fleet callers onto the shared base-branch name rule (`base_branch_name` / `baseBranchName` / `branch_name`); 085 fixed only the review, size, done-guard and branch-hook readers.
- [follow-up] Review memory misses a re-worded, owner-decided finding: seen on the platform as B12 under 3 fingerprints. Match on more than the fingerprint of the exact wording.
