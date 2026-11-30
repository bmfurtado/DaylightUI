#!/usr/bin/env bash
# Rebuilds the shared build branch: the newest upstream release tag with every
# feat/* and fix/* branch of the fork merged on top.
#
# A branch that conflicts is left out (and listed in $WORK/conflicts.tsv) so
# one bad branch never blocks the others. A branch upstream already contains
# is reported as merged and adds nothing.
#
# The build branch is a plain line of snapshot commits, one per change, each
# holding the merged tree without .github/workflows. That keeps upstream's
# release workflow off the branch, and lets the default Actions token push it
# (that token may not push commits that touch workflow files).
#
# Environment:
#   ORIGIN        remote of the fork                      (default: origin)
#   UPSTREAM      remote of dayightt/DaylightUI           (default: upstream)
#   BASE          upstream tag or branch to build on      (default: newest vX.Y.Z tag)
#   BUILD_BRANCH  branch to publish on the fork           (default: build)
#   PUSH          "true" to push; anything else is a dry run
#   WORK          scratch directory                       (default: a new temp dir)
set -euo pipefail

ORIGIN=${ORIGIN:-origin}
UPSTREAM=${UPSTREAM:-upstream}
BASE=${BASE:-}
BUILD_BRANCH=${BUILD_BRANCH:-build}
PUSH=${PUSH:-false}
WORK=${WORK:-$(mktemp -d)}

mkdir -p "$WORK"
tree_dir="$WORK/tree"
: > "$WORK/conflicts.tsv"
: > "$WORK/summary.md"

out() { if [ -n "${GITHUB_OUTPUT:-}" ]; then echo "$1" >> "$GITHUB_OUTPUT"; fi; }
cleanup() { git worktree remove --force "$tree_dir" >/dev/null 2>&1 || true; }
trap cleanup EXIT

if [ -z "$BASE" ]; then
  BASE=$(git ls-remote --tags --refs "$UPSTREAM" 'v*' \
    | awk -F/ '{print $NF}' \
    | grep -E '^v[0-9]+(\.[0-9]+)*$' \
    | sort -V | tail -n 1)
  if [ -z "$BASE" ]; then echo "::error::No upstream release tag found"; exit 1; fi
fi

# What the build is made from: the base and the head of every feat/fix
# branch. Each build commit records it, so a run that finds the same inputs
# stops here, before downloading anything. That is what makes it cheap to
# poll every few minutes.
inputs=$( {
  git ls-remote "$UPSTREAM" "refs/tags/$BASE" "refs/heads/$BASE"
  git ls-remote "$ORIGIN" 'refs/heads/feat/*' 'refs/heads/fix/*' | sort -k2
} | git hash-object --stdin)
if [ -n "${GH_TOKEN:-}" ] && [ -n "${GITHUB_REPOSITORY:-}" ]; then
  built=$(gh api "repos/$GITHUB_REPOSITORY/commits/$BUILD_BRANCH" --jq .commit.message 2>/dev/null \
    | sed -n 's/^Inputs: //p' || true)
  if [ "$built" = "$inputs" ]; then
    echo "Nothing new: $BASE and the feat/fix branches are as last built."
    out "skipped=true"
    exit 0
  fi
fi
out "skipped=false"

git fetch --quiet --prune "$ORIGIN" "+refs/heads/*:refs/remotes/$ORIGIN/*"
git fetch --quiet --prune --tags --force "$UPSTREAM" "+refs/heads/*:refs/remotes/$UPSTREAM/*"
if base_sha=$(git rev-parse --verify -q "refs/tags/$BASE^{commit}"); then :
elif base_sha=$(git rev-parse --verify -q "refs/remotes/$UPSTREAM/$BASE^{commit}"); then :
else echo "::error::'$BASE' is neither an upstream tag nor an upstream branch"; exit 1
fi
echo "Base: $BASE ($(git rev-parse --short "$base_sha"))"

branches=$(git for-each-ref --format='%(refname:lstrip=3)' \
  "refs/remotes/$ORIGIN/feat" "refs/remotes/$ORIGIN/fix" | sort)

git worktree add --quiet --detach "$tree_dir" "$base_sha"
cd "$tree_dir"
# Through the environment, not git config: a worktree shares its repository's
# config, and a local dry run must not change the identity of the clone.
export GIT_AUTHOR_NAME="github-actions[bot]" GIT_COMMITTER_NAME="github-actions[bot]"
export GIT_AUTHOR_EMAIL="41898282+github-actions[bot]@users.noreply.github.com"
export GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"

merged=""; upstreamed=""; conflicted=""
for branch in $branches; do
  ref="refs/remotes/$ORIGIN/$branch"
  short=$(git rev-parse --short "$ref")
  if git merge-base --is-ancestor "$ref" HEAD; then
    echo "Already in $BASE: $branch"
    upstreamed="$upstreamed$branch $short"$'\n'
  elif git merge --quiet --no-ff --no-edit -m "Merge $branch" "$ref" >/dev/null 2>&1; then
    echo "Merged: $branch"
    merged="$merged$branch $short"$'\n'
  else
    files=$(git diff --name-only --diff-filter=U | paste -sd ',' -)
    git merge --abort 2>/dev/null || git reset --quiet --hard HEAD
    echo "::warning::Conflict, left out: $branch ($files)"
    conflicted="$conflicted$branch $short"$'\n'
    printf '%s\t%s\n' "$branch" "$files" >> "$WORK/conflicts.tsv"
  fi
done

git rm -r --quiet --ignore-unmatch .github/workflows
tree=$(git write-tree)

names=$(printf '%s' "$merged" | awk '{print $1}' | paste -sd ',' - | sed 's/,/, /g')
subject="Build: $BASE${names:+ + $names}"
{
  echo "$subject"
  echo
  echo "Base: $BASE $(git rev-parse --short "$base_sha")"
  if [ -n "$merged" ]; then echo; echo "Merged:"; printf '%s' "$merged" | sed 's/^/  /'; fi
  if [ -n "$conflicted" ]; then echo; echo "Left out (conflict):"; printf '%s' "$conflicted" | sed 's/^/  /'; fi
  if [ -n "$upstreamed" ]; then echo; echo "Already upstream:"; printf '%s' "$upstreamed" | sed 's/^/  /'; fi
  echo
  echo "Inputs: $inputs"
} > "$WORK/message.txt"

{
  echo "### $subject"
  echo
  echo '```'
  tail -n +3 "$WORK/message.txt" | grep -v '^Inputs: ' 
  echo '```'
} >> "$WORK/summary.md"

prev=$(git rev-parse --verify -q "refs/remotes/$ORIGIN/$BUILD_BRANCH^{commit}" || true)
# Same tree but different inputs (a left-out branch moved and still conflicts,
# say) still gets a commit, so the branch always records what it was built from.
if [ -n "$prev" ] && [ "$(git rev-parse "$prev^{tree}")" = "$tree" ] \
  && [ "$(git log -1 --format=%B "$prev" | sed -n 's/^Inputs: //p')" = "$inputs" ]; then
  echo "Build branch is already up to date ($(git rev-parse --short "$prev"))."
  out "changed=false"
else
  commit=$(git commit-tree "$tree" ${prev:+-p "$prev"} -F "$WORK/message.txt")
  echo "New build commit $(git rev-parse --short "$commit"): $subject"
  if [ "$PUSH" = "true" ]; then
    git push --quiet "$ORIGIN" "$commit:refs/heads/$BUILD_BRANCH"
    echo "Pushed to $BUILD_BRANCH."
  else
    echo "Dry run: not pushed."
  fi
  out "changed=true"
fi
if [ -s "$WORK/conflicts.tsv" ]; then out "conflicts=true"; else out "conflicts=false"; fi
