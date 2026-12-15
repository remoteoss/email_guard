#!/usr/bin/env bash
# Opens, updates or closes the one pull request that updates the domain lists.
#
# Usage: scripts/open_update_pr.sh <out_dir> <changed>
#   out_dir: the folder scripts/update_lists.sh wrote. changed: its "changed" output.
#
# Run on a master checkout after scripts/update_lists.sh. When the lists changed, it commits them
# on the update-domain-lists branch with the next patch version and a CHANGELOG line, force-pushes
# the branch (it is rebuilt from master every run) and opens a pull request, or updates the open
# one. When nothing changed, it closes that pull request. A person reviews and merges it; the merge
# releases the new version.
# Needs push access to origin and gh with GH_TOKEN. GITHUB_SERVER_URL, GITHUB_REPOSITORY and
# GITHUB_RUN_ID link the run.
set -euo pipefail
export LC_ALL=C

out=${1:?usage: scripts/open_update_pr.sh <out_dir> <changed>}
changed=${2:?usage: scripts/open_update_pr.sh <out_dir> <changed>}
branch=update-domain-lists
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
run_url="${GITHUB_SERVER_URL:-}/${GITHUB_REPOSITORY:-}/actions/runs/${GITHUB_RUN_ID:-}"

count() {
  wc -l <"$1" | tr -d ' '
}

pr=$(gh pr list --head "$branch" --state open --json number | jq -r '.[0].number // empty')

if [[ $changed != true ]]; then
  if [[ -n $pr ]]; then
    gh pr close "$pr" --comment "The sources match master again ($run_url), so this update is no longer needed."
  fi
  echo "The lists did not change"
  exit 0
fi

# Only the lists may differ from HEAD.
git diff --quiet HEAD -- . ':!priv/disposable_list.txt' ':!priv/free_list.txt' || {
  echo "error: files other than the lists changed" >&2
  exit 1
}

version=$(sed -nE 's/^  @version "([0-9]+\.[0-9]+\.[0-9]+)"$/\1/p' mix.exs)
[[ -n $version ]] || {
  echo "error: no @version in mix.exs" >&2
  exit 1
}
if git rev-parse -q --verify "refs/tags/$version" >/dev/null; then
  IFS=. read -r major minor patch <<<"$version"
  version="$major.$minor.$((patch + 1))"
  sed -i.bak -E "s/^  @version \"[0-9.]+\"$/  @version \"$version\"/" mix.exs && rm mix.exs.bak
fi

line="- Updated the domain lists from their sources: disposable -$(count "$out/disposable_removed.txt") +$(count "$out/disposable_added.txt"), free -$(count "$out/free_removed.txt") +$(count "$out/free_added.txt")."
changelog=$(mktemp)
trap 'rm -f "$changelog"' EXIT
if grep -qE "^# $version( |$)" CHANGELOG.md; then
  # The version is not released yet and already has a section: add the line to it.
  awk -v heading="^# $version( |\$)" -v line="$line" '{ print } $0 ~ heading { print line }' CHANGELOG.md >"$changelog"
else
  {
    head -n 1 CHANGELOG.md
    echo
    echo "# $version"
    echo "$line"
    tail -n +2 CHANGELOG.md
  } >"$changelog"
fi
cp "$changelog" CHANGELOG.md

title="chore(lists): update the domain lists ($version)"
git checkout -q -B "$branch"
git add priv/disposable_list.txt priv/free_list.txt mix.exs CHANGELOG.md
git commit -q -m "$title"
git push -q --force origin "$branch"

body="$out/pr_body.md"
list_domains() {
  local file=$1 label=$2 n
  n=$(count "$file")
  [[ $n -gt 0 ]] || return 0
  echo
  echo "<details><summary>$label ($n)</summary>"
  echo
  head -500 "$file" | sed 's/^/- /'
  [[ $n -le 500 ]] || echo "- ... and $((n - 500)) more: see the domain-lists artifact of the run"
  echo
  echo "</details>"
}
{
  echo "The monthly update found changes in the sources. Run: $run_url (its domain-lists artifact has every domain)."
  echo
  cat "$out/summary.md"
  echo
  echo "Check the removals first: a domain that leaves both lists becomes trusted by consumers."
  echo "To keep a domain on a list or off both lists, change the files in \`priv/sources/\` in a separate pull request, then run this workflow again. Do not push to this branch: the next run rebuilds it from master."
  echo "Merging this pull request releases $version."
  list_domains "$out/disputed.txt" "Disposable here, but microlink says neither free nor disposable (add real companies to not_email_providers.txt)"
  list_domains "$out/disposable_removed.txt" "Leave the disposable list"
  list_domains "$out/free_removed.txt" "Leave the free list"
  list_domains "$out/disposable_added.txt" "Join the disposable list"
  list_domains "$out/free_added.txt" "Join the free list"
} >"$body"

if [[ -n $pr ]]; then
  gh pr edit "$pr" --title "$title" --body-file "$body"
  echo "Updated pull request #$pr"
else
  gh pr create --base master --head "$branch" --title "$title" --body-file "$body"
fi
