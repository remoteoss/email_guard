#!/usr/bin/env bash
# Rebuilds priv/disposable_list.txt and priv/free_list.txt from open-source lists:
#
#   disposable = (mailchecker + priv/sources/extra_disposable.txt)
#                - priv/sources/not_email_providers.txt
#   free       = ((microlink - the disposable lists microlink merges in)
#                 + (priv/sources/free_list_base.txt - microlink's inactive domains))
#                - microlink's allowlist - priv/sources/not_email_providers.txt - disposable
#
# microlink's domains.json is HubSpot's free list merged with five disposable lists, so those
# five come off to leave the free part. microlink drops a domain when a company claims it (its
# allowlist) or when it can no longer receive email (its inactive list); those domains leave the
# free list, the 1.2.3 base list included. If microlink adds or drops a source, the script stops so
# a person can update the list below. A source that is too small or fails to download stops the
# script before any list changes.
#
# Usage: scripts/update_lists.sh [out_dir]
# Writes <list>_added.txt, <list>_removed.txt, disputed.txt (disposable domains that microlink's
# allowlist names) and summary.md to out_dir (default: a temp dir).
# Prints changed=true|false, also to $GITHUB_OUTPUT when it is set.
set -euo pipefail
export LC_ALL=C

MAILCHECKER_URL=${MAILCHECKER_URL:-https://raw.githubusercontent.com/FGRibreau/mailchecker/master/list.txt}
MICROLINK=${MICROLINK:-https://raw.githubusercontent.com/microlinkhq/free-email-domains/master}
MICROLINK_URL=${MICROLINK_URL:-$MICROLINK/domains.json}
MICROLINK_INACTIVE_URL=${MICROLINK_INACTIVE_URL:-$MICROLINK/inactive-domains.json}
MICROLINK_ALLOWLIST_URL=${MICROLINK_ALLOWLIST_URL:-$MICROLINK/scripts/sources.mjs}
# The disposable lists microlink merges in (its scripts/sources.mjs), with the minimum size
# microlink itself expects of each.
MICROLINK_DISPOSABLE_SOURCES=(
  "https://raw.githubusercontent.com/castle/disposable-email-domains/master/disposable-email-domains.txt 500"
  "https://raw.githubusercontent.com/disposable-email-domains/disposable-email-domains/main/disposable_email_blocklist.conf 4500"
  "https://raw.githubusercontent.com/groundcat/disposable-email-domain-list/master/domains.txt 12000"
  "https://raw.githubusercontent.com/7c/fakefilter/main/txt/data.txt 2000"
  "https://raw.githubusercontent.com/unkn0w/disposable-email-domain-list/main/domains.txt 1800"
)
MICROLINK_FREE_SOURCE="https://f.hubspotusercontent40.net/hubfs/2832391/Marketing/Lead-Capture/free-domains-2.csv"
MIN_MAILCHECKER=${MIN_MAILCHECKER:-40000}
MIN_MICROLINK=${MIN_MICROLINK:-20000}
MIN_INACTIVE=${MIN_INACTIVE:-1000}
MIN_ALLOWLIST=${MIN_ALLOWLIST:-20}
MAX_ALLOWLIST=${MAX_ALLOWLIST:-200}

root=$(cd "$(dirname "$0")/.." && pwd)
priv="$root/priv"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
out=${1:-$(mktemp -d)}
mkdir -p "$out"

fail() {
  echo "error: $*" >&2
  exit 1
}

fetch() {
  curl --fail --silent --show-error --location --retry 3 --max-time 120 "$1" -o "$2" ||
    fail "could not download $1"
}

# Lowercases, trims, drops comments, blank lines and anything that is not a domain, and sorts.
normalize() {
  tr '[:upper:]' '[:lower:]' |
    sed -e 's/#.*//' -e 's/[[:space:]]//g' |
    grep -E '^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$' |
    sort -u || true
}

json_domains() {
  jq -r '.[]' "$1" | normalize >"$2" || fail "$3 is not a JSON array of strings"
}

require_count() {
  local file=$1 min=$2 name=$3 count
  count=$(wc -l <"$file" | tr -d ' ')
  [[ $count -ge $min ]] || fail "$name has $count domains, expected at least $min"
  echo "$name: $count domains"
}

fetch "$MAILCHECKER_URL" "$work/mailchecker.raw"
fetch "$MICROLINK_URL" "$work/microlink.json"
fetch "$MICROLINK_INACTIVE_URL" "$work/inactive.json"
fetch "$MICROLINK_ALLOWLIST_URL" "$work/sources.mjs"

normalize <"$work/mailchecker.raw" >"$work/mailchecker.txt"
json_domains "$work/microlink.json" "$work/microlink.txt" "microlink's domains.json"
json_domains "$work/inactive.json" "$work/inactive.txt" "microlink's inactive-domains.json"
# The allowlist is a JavaScript array: `export const ALLOWLIST = [ 'a.com', ... ]`.
awk '/^export const ALLOWLIST = \[/ { inside = 1; next } inside && /^[[:space:]]*\]|^export / { inside = 0 } inside' \
  "$work/sources.mjs" | tr -d "',\"" | normalize >"$work/allowlist.txt"

require_count "$work/mailchecker.txt" "$MIN_MAILCHECKER" "mailchecker"
require_count "$work/microlink.txt" "$MIN_MICROLINK" "microlink"
require_count "$work/inactive.txt" "$MIN_INACTIVE" "microlink inactive domains"
require_count "$work/allowlist.txt" "$MIN_ALLOWLIST" "microlink allowlist"
# A much longer allowlist means the parse above read past the end of the array.
[[ $(wc -l <"$work/allowlist.txt") -le $MAX_ALLOWLIST ]] ||
  fail "microlink allowlist has more than $MAX_ALLOWLIST domains; check how scripts/sources.mjs changed"

# Stop if microlink's sources are not the ones this script knows.
grep -oE "url: '[^']+'" "$work/sources.mjs" | sed -E "s/^url: '(.*)'$/\1/" | sort >"$work/their_sources.txt"
{
  echo "$MICROLINK_FREE_SOURCE"
  for source in "${MICROLINK_DISPOSABLE_SOURCES[@]}"; do echo "${source% *}"; done
} | sort >"$work/our_sources.txt"
cmp -s "$work/their_sources.txt" "$work/our_sources.txt" ||
  fail "microlink's sources changed; update MICROLINK_DISPOSABLE_SOURCES. Diff (ours vs theirs):
$(diff "$work/our_sources.txt" "$work/their_sources.txt" || true)"

: >"$work/microlink_disposable.raw"
i=0
for source in "${MICROLINK_DISPOSABLE_SOURCES[@]}"; do
  i=$((i + 1))
  fetch "${source% *}" "$work/source_$i.raw"
  normalize <"$work/source_$i.raw" >"$work/source_$i.txt"
  require_count "$work/source_$i.txt" "${source##* }" "${source% *}"
  cat "$work/source_$i.txt" >>"$work/microlink_disposable.raw"
done
sort -u "$work/microlink_disposable.raw" >"$work/microlink_disposable.txt"

normalize <"$priv/sources/not_email_providers.txt" >"$work/ours.txt"
normalize <"$priv/sources/extra_disposable.txt" >"$work/extra_disposable.txt"
normalize <"$priv/sources/free_list_base.txt" >"$work/base.txt"

sort -u "$work/mailchecker.txt" "$work/extra_disposable.txt" |
  comm -23 - "$work/ours.txt" >"$work/disposable.txt"
# The sources disagree on these: mailchecker calls them disposable, microlink calls them neither.
comm -12 "$work/disposable.txt" "$work/allowlist.txt" >"$out/disputed.txt"
comm -23 "$work/base.txt" "$work/inactive.txt" >"$work/base_active.txt"
comm -23 "$work/microlink.txt" "$work/microlink_disposable.txt" |
  sort -u - "$work/base_active.txt" |
  comm -23 - "$work/allowlist.txt" |
  comm -23 - "$work/ours.txt" |
  comm -23 - "$work/disposable.txt" >"$work/free.txt"

changed=false
{
  echo "| List | Before | After | Removed | Added |"
  echo "|---|---:|---:|---:|---:|"
} >"$out/summary.md"

for list in disposable free; do
  current="$priv/${list}_list.txt"
  normalize <"$current" >"$work/${list}_old.txt"
  comm -13 "$work/${list}_old.txt" "$work/$list.txt" >"$out/${list}_added.txt"
  comm -23 "$work/${list}_old.txt" "$work/$list.txt" >"$out/${list}_removed.txt"

  before=$(wc -l <"$work/${list}_old.txt" | tr -d ' ')
  after=$(wc -l <"$work/$list.txt" | tr -d ' ')
  added=$(wc -l <"$out/${list}_added.txt" | tr -d ' ')
  removed=$(wc -l <"$out/${list}_removed.txt" | tr -d ' ')
  echo "| $list | $before | $after | $removed | $added |" >>"$out/summary.md"
  echo "$list: $before -> $after (-$removed +$added)"

  if ! cmp -s "$work/$list.txt" "$current"; then
    changed=true
    cp "$work/$list.txt" "$current"
  fi
done

echo "changed=$changed"
[[ -z ${GITHUB_OUTPUT:-} ]] || echo "changed=$changed" >>"$GITHUB_OUTPUT"
