#!/usr/bin/env bash
# Tags and releases the version in mix.exs, when it has no tag or no GitHub Release yet.
#
# Usage: scripts/release.sh
# Run on master; it does nothing when the version is already released. The release notes give the
# domains removed and added since the previous tag, and the full lists are attached.
# Needs a clone with tags (fetch-depth: 0), push access to origin for the tag, and gh with
# GH_TOKEN.
set -euo pipefail
export LC_ALL=C

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

count() {
  wc -l <"$1" | tr -d ' '
}

version=$(sed -nE 's/^  @version "([0-9]+\.[0-9]+\.[0-9]+)"$/\1/p' mix.exs)
[[ -n $version ]] || {
  echo "error: no @version in mix.exs" >&2
  exit 1
}

tagged=false
git rev-parse -q --verify "refs/tags/$version" >/dev/null && tagged=true
if [[ $tagged == true ]]; then
  draft=$(gh release view "$version" --json isDraft --jq .isDraft 2>/dev/null || echo none)
  if [[ $draft == false ]]; then
    echo "$version is already released; nothing to do"
    exit 0
  fi
  # gh publishes a release only after its assets upload, so an interrupted run leaves a draft.
  # Delete it (the tag stays) and create the release again.
  [[ $draft != true ]] || gh release delete "$version" --yes
fi
# Read the lists from the tag when it exists: master can move on between a failed run and its retry.
ref=HEAD
[[ $tagged == false ]] || ref="refs/tags/$version"

previous=$(git tag --list '[0-9]*.[0-9]*.[0-9]*' --sort=-v:refname | grep -vx "$version" | head -1)
for list in disposable free; do
  git show "$previous:priv/${list}_list.txt" | tr '[:upper:]' '[:lower:]' | sort -u >"$work/old.txt"
  git show "$ref:priv/${list}_list.txt" | sort -u >"$work/new.txt"
  comm -23 "$work/old.txt" "$work/new.txt" >"$work/${list}_removed.txt"
  comm -13 "$work/old.txt" "$work/new.txt" >"$work/${list}_added.txt"
done

notes="$work/notes.md"
assets=()
{
  echo "Domain list changes since $previous."
  echo
  echo "| List | Removed | Added |"
  echo "|---|---:|---:|"
  for list in disposable free; do
    echo "| $list | $(count "$work/${list}_removed.txt") | $(count "$work/${list}_added.txt") |"
  done
  # Removals first: a domain that leaves a list is the change a consumer must check.
  for list in disposable free; do
    for kind in removed added; do
      file="$work/${list}_${kind}.txt"
      [[ -s $file ]] || continue
      assets+=("$file")
      echo
      echo "<details><summary>$list, $kind ($(count "$file"))</summary>"
      echo
      if [[ $(count "$file") -le 500 ]]; then
        sed 's/^/- /' "$file"
      else
        echo "Too many to list here: see the attached ${list}_${kind}.txt."
      fi
      echo
      echo "</details>"
    done
  done
} >"$notes"

# A run that pushed the tag but failed to create the release creates only the release.
if [[ $tagged == false ]]; then
  git tag -a "$version" -m "$version"
  git push -q origin "refs/tags/$version"
fi
gh release create "$version" --title "$version" --notes-file "$notes" --verify-tag ${assets[@]+"${assets[@]}"}
echo "Released $version"
